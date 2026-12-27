unit DelphiButton;

{ Delphi's TBitBtn for a converted project: a button with a picture. The platform's TButton draws the button, this one
  the picture and the caption as Layout, Margin and Spacing say. A bitmap is seen through where it has the color of its
  lowest left point, as in Delphi, unless it has an alpha channel. Without a bitmap it is the picture ImageIndex of Images. Kind sets the caption and what the button answers; it
  brings no picture of its own. lumi migrate puts the unit into the project; it is the project's from then on. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.UITypes, Vcl.Graphics, Vcl.Controls, Vcl.Direct2D, Vcl.ButtonTypes,
  Vcl.ImgList, Vcl.Buttons;

type
  TButtonLayout = (blGlyphLeft, blGlyphRight, blGlyphTop, blGlyphBottom);
  TBitBtnKind = (bkCustom, bkOK, bkCancel, bkHelp, bkYes, bkNo, bkClose, bkAbort, bkRetry, bkIgnore, bkAll);
  TNumGlyphs = 1..4;

  TBitBtn = class(Vcl.Buttons.TButton)
  private
    FGlyph: TBitmap;
    FNumGlyphs: TNumGlyphs;
    FLayout: TButtonLayout;
    FKind: TBitBtnKind;
    FMargin, FSpacing: Integer;
    { its own: the platform's button would draw them its way }
    FLink: TImageListLink;
    FImageIndex, FIconSize: Integer;
    procedure SetIconSize(AValue: Integer);
    function GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    procedure SetImageIndex(AValue: Integer);
    function HasPicture: Boolean;
    procedure GlyphChanged(Sender: TObject);
    procedure SetGlyph(AValue: TBitmap);
    procedure SetNumGlyphs(AValue: TNumGlyphs);
    procedure SetLayout(AValue: TButtonLayout);
    procedure SetKind(AValue: TBitBtnKind);
    procedure SetMargin(AValue: Integer);
    procedure SetSpacing(AValue: Integer);
    { the platform draws caption and icon only while there is no picture here }
    procedure ShareWork;
    { the first of the pictures in Glyph, or the second one of a button that is off, with its clear points; nil: none }
    function PictureOfState: TBitmap;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Glyph: TBitmap read FGlyph write SetGlyph;
    property Images: TImageList read GetImages write SetImages;
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    { how large a picture of Images is }
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    { pictures side by side in Glyph: up, off, down, stays down }
    property NumGlyphs: TNumGlyphs read FNumGlyphs write SetNumGlyphs default 1;
    property Layout: TButtonLayout read FLayout write SetLayout default blGlyphLeft;
    property Kind: TBitBtnKind read FKind write SetKind default bkCustom;
    { from the edge to the picture; -1: picture and caption are in the middle }
    property Margin: Integer read FMargin write SetMargin default -1;
    { between picture and caption; -1: the same as to the edge }
    property Spacing: Integer read FSpacing write SetSpacing default 4;
  end;

implementation

uses
  System.Math, System.Utils, Vcl.Themes;

constructor TBitBtn.Create(AOwner: TComponent);
begin
  inherited;
  FGlyph := TBitmap.Create;
  FGlyph.OnChange := GlyphChanged;
  FLink := TImageListLink.Create(Self);
  FImageIndex := -1;
  FIconSize := 16;
  FNumGlyphs := 1;
  FMargin := -1;
  FSpacing := 4;
end;

destructor TBitBtn.Destroy;
begin
  if Assigned(FGlyph) then
    FGlyph.OnChange := nil;
  FreeAndNil(FGlyph);
  FreeAndNil(FLink);
  inherited;
end;

procedure TBitBtn.ShareWork;
begin
  var Wanted: TButtonDisplay := if HasPicture then bdIcon else bdIconText;
  if Display <> Wanted then
    Display := Wanted;
end;

function TBitBtn.HasPicture: Boolean;
begin
  Result := not FGlyph.Empty or (Assigned(FLink.Images) and FLink.Images.IsValidIndex(FImageIndex));
end;

function TBitBtn.GetImages: TImageList;
begin
  Result := FLink.Images;
end;

procedure TBitBtn.SetImages(AValue: TImageList);
begin
  FLink.Images := AValue;
  GlyphChanged(nil);
end;

procedure TBitBtn.SetImageIndex(AValue: Integer);
begin
  FImageIndex := AValue;
  GlyphChanged(nil);
end;

procedure TBitBtn.SetIconSize(AValue: Integer);
begin
  FIconSize := AValue;
  Invalidate;
end;

procedure TBitBtn.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if Assigned(FLink) then
    FLink.HandleNotification(AComponent, Operation);
end;

procedure TBitBtn.GlyphChanged(Sender: TObject);
begin
  ShareWork;
  Invalidate;
end;

procedure TBitBtn.SetGlyph(AValue: TBitmap);
begin
  FGlyph.Assign(AValue);
  { a picture twice or more as wide as it is high has one for each state }
  if not (csLoading in ComponentState) and Assigned(AValue) and (AValue.Height > 0) and (AValue.Width mod AValue.Height = 0) then
    FNumGlyphs := EnsureRange(AValue.Width div AValue.Height, 1, 4);
  GlyphChanged(nil);
end;

procedure TBitBtn.SetNumGlyphs(AValue: TNumGlyphs);
begin
  FNumGlyphs := AValue;
  Invalidate;
end;

procedure TBitBtn.SetLayout(AValue: TButtonLayout);
begin
  FLayout := AValue;
  Invalidate;
end;

procedure TBitBtn.SetMargin(AValue: Integer);
begin
  FMargin := AValue;
  Invalidate;
end;

procedure TBitBtn.SetSpacing(AValue: Integer);
begin
  FSpacing := AValue;
  Invalidate;
end;

procedure TBitBtn.SetKind(AValue: TBitBtnKind);
const
  Captions: array[TBitBtnKind] of string = ('', 'OK', 'Cancel', '&Help', '&Yes', '&No', '&Close', 'Abort', '&Retry', '&Ignore', 'Yes to &All');
  Answers: array[TBitBtnKind] of TModalResult = (mrNone, mrOk, mrCancel, mrNone, mrYes, mrNo, mrClose, mrAbort, mrRetry, mrIgnore, mrAll);
begin
  FKind := AValue;
  if AValue = bkCustom then
    Exit;
  Caption := Captions[AValue];
  ModalResult := Answers[AValue];
  Default := AValue in [bkOK, bkYes];
  Cancel := AValue in [bkCancel, bkNo];
end;

function TBitBtn.PictureOfState: TBitmap;
type
  TPoints = array[0..MaxInt div 4 - 1] of Cardinal;
begin
  if FGlyph.Empty then
    Exit(nil);
  var Count := if FGlyph.Width mod FNumGlyphs = 0 then Integer(FNumGlyphs) else 1;
  var Size := Point(FGlyph.Width div Count, FGlyph.Height);
  var From := if not Enabled and (Count > 1) then Size.X else 0;
  var HasAlpha := (FGlyph.PixelFormat <> pf24bit) and (FGlyph.AlphaFormat <> afIgnored);

  var Whole := autofree TBitmap.Create;
  Whole.Assign(FGlyph);
  Whole.PixelFormat := pf32bit;
  if not HasAlpha then
  begin
    Whole.AlphaFormat := afIgnored;
    Whole.Canvas.Draw(0, 0, FGlyph);
    GdiFlush;
  end;

  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(Size.X, Size.Y);
  var Clear := TPoints(Whole.ScanLine[Size.Y - 1]^)[From] and $FFFFFF;
  for var Y := 0 to Size.Y - 1 do
    for var X := 0 to Size.X - 1 do
    begin
      var Color := TPoints(Whole.ScanLine[Y]^)[From + X];
      if not HasAlpha then
        Color := if (Color and $FFFFFF) = Clear then 0 else Color or $FF000000
      else if (Color shr 24) = 0 then
        Color := 0;
      { no picture for a button that is off: a pale gray one }
      if not Enabled and (Count = 1) and (Color <> 0) then
      begin
        var Gray: Cardinal := 128 + (((Color shr 16) and $FF) * 3 + ((Color shr 8) and $FF) * 6 + (Color and $FF)) div 20;
        Color := (Color and $FF000000) or (Gray shl 16) or (Gray shl 8) or Gray;
      end;
      TPoints(Result.ScanLine[Y]^)[X] := Color;
    end;
  Result.AlphaFormat := afDefined;
end;

procedure TBitBtn.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ShareWork;
  inherited;
  if not HasPicture then
    Exit;

  { nil: a picture of Images }
  var Shown := autofree PictureOfState;
  var PictureWidth := MulDiv(if Assigned(Shown) then Shown.Width else FIconSize, CurrentPPI, 96);
  var PictureHeight := if Assigned(Shown) then MulDiv(Shown.Height, CurrentPPI, 96) else PictureWidth;
  var Style := ResolvedStyle(ButtonState);
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  StyleApplyFont(Style);
  { as the button shows it: with the letter of "확인(&O)" }
  var HotkeyAt, HotkeyLength: Integer;
  var CaptionWidth := if Caption = '' then 0
    else D2D.TextWidth(StripAccelKeepMnemonic(Caption, HotkeyAt, HotkeyLength)) + 2;
  var CaptionHeight := if Caption = '' then 0 else D2D.TextHeight(Caption);

  { along the way picture and caption are lined up }
  var IsAcross := FLayout in [blGlyphLeft, blGlyphRight];
  var Whole := if IsAcross then ClientWidth else ClientHeight;
  var PictureSize := if IsAcross then PictureWidth else PictureHeight;
  var CaptionSize := if IsAcross then CaptionWidth else CaptionHeight;
  var Free := Max(Whole - PictureSize - CaptionSize, 0);
  var Edge := if FMargin >= 0 then MulDiv(FMargin, CurrentPPI, 96) else -1;
  var Between := if Caption = '' then 0 else if FSpacing >= 0 then MulDiv(FSpacing, CurrentPPI, 96)
    else if Edge >= 0 then Max((Free - Edge) div 2, 0) else Free div 3;
  if Edge < 0 then
    Edge := Max((Free - Between) div 2, 0);

  var PictureAt := if FLayout in [blGlyphLeft, blGlyphTop] then Edge else Whole - Edge - PictureSize;
  var Place := if IsAcross then Rect(PictureAt, (ClientHeight - PictureHeight) div 2, 0, 0) else Rect((ClientWidth - PictureWidth) div 2, PictureAt, 0, 0);
  Place.Right := Place.Left + PictureWidth;
  Place.Bottom := Place.Top + PictureHeight;
  if Assigned(Shown) then
    D2D.DrawBitmapAlpha(Shown, Place)
  else
    FLink.Images.Draw(D2D, FImageIndex, Place.Left, Place.Top, PictureWidth, Theme('text'), if Enabled then 1.0 else 0.4);

  if Caption = '' then
    Exit;
  var Letters := ClientRect;
  case FLayout of
    blGlyphLeft: Letters := Rect(Place.Right + Between, 0, Min(Place.Right + Between + CaptionWidth, ClientWidth), ClientHeight);
    blGlyphRight: Letters := Rect(Max(Place.Left - Between - CaptionWidth, 0), 0, Place.Left - Between, ClientHeight);
    blGlyphTop: Letters := Rect(0, Place.Bottom + Between, ClientWidth, Min(Place.Bottom + Between + CaptionHeight, ClientHeight));
    blGlyphBottom: Letters := Rect(0, Max(Place.Top - Between - CaptionHeight, 0), ClientWidth, Place.Top - Between);
  end;
  var IsDrawn: Boolean;
  var Color := StyleTextColor(Style, if Enabled then Theme('text') else Theme('text.secondary'), IsDrawn);
  if IsDrawn then
    D2D.DrawTextRect(Letters, Caption, if IsAcross then taLeftJustify else taCenter, Color, 1.0, 0);
end;

end.
