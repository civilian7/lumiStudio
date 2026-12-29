unit Vcl.Base.StdCtrls;

{ The picture box (Delphi's TImage) on the windowless foundation: a picture fitted or stretched in its box,
  whose look is CSS (type selector Image). The other standard controls - label, button, edit, check box,
  radio button, group box - are SC's, in the controls package (Vcl.Labels, Vcl.Buttons, Vcl.Edit, Vcl.CheckControls). }

interface

uses
  SysUtils, Classes, Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Controls;

type
  { A picture: fitted inside the control keeping its shape (Proportional,
    the default) or stretched to it. Its box (background, border) is CSS,
    type selector Image. }
  TImage = class(TControl)
  private
    FPicture: TPicture;
    FProportional: Boolean;
    FParentShowHint: Boolean;
    FShowHint: Boolean;
    function IsShowHintStored: Boolean;
    procedure SetPicture(AValue: TPicture);
    procedure SetShowHint(AValue: Boolean);
    procedure SetProportional(AValue: Boolean);
    procedure PictureChanged(Sender: TObject);
  protected
    procedure Paint(ACanvas: TCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Picture: TPicture read FPicture write SetPicture;
    property Proportional: Boolean read FProportional write SetProportional default True;
    { Delphi's: the Hint shows when ShowHint is set, here or - with ParentShowHint - on the parent }
    property ParentShowHint: Boolean read FParentShowHint write FParentShowHint default True;
    property ShowHint: Boolean read HintShown write SetShowHint stored IsShowHintStored;

  public
    function AutomationKind: TAutomationKind; override;
    function HintShown: Boolean; override;
    function WantsDesignFrame: Boolean; override;
  end;

implementation

uses
  Vcl.FormFile;

{ TImage }

constructor TImage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FProportional := True;
  FParentShowHint := True;
  FPicture := TPicture.Create;
  FPicture.OnChange := PictureChanged;
end;

destructor TImage.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TImage.SetPicture(AValue: TPicture);
begin
  FPicture.Assign(AValue);
end;

procedure TImage.SetProportional(AValue: Boolean);
begin
  if FProportional = AValue then
    Exit;
  FProportional := AValue;
  Changed;
end;

procedure TImage.PictureChanged(Sender: TObject);
begin
  Changed;
end;

procedure TImage.Paint(ACanvas: TCanvas);
begin
  var Style := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, Style);
  if FPicture.Empty then
    Exit;
  var BoxWidth: Single := Width - 2 * Style.Padding;
  var BoxHeight: Single := Height - 2 * Style.Padding;
  if (BoxWidth <= 0) or (BoxHeight <= 0) or (FPicture.Width = 0) or (FPicture.Height = 0) then
    Exit;
  var DrawWidth := BoxWidth;
  var DrawHeight := BoxHeight;
  if FProportional then
  begin
    var Scale := BoxWidth / FPicture.Width;
    if FPicture.Height * Scale > BoxHeight then
      Scale := BoxHeight / FPicture.Height;
    DrawWidth := FPicture.Width * Scale;
    DrawHeight := FPicture.Height * Scale;
  end;
  ACanvas.DrawPicture(FPicture, Style.Padding + (BoxWidth - DrawWidth) / 2, Style.Padding + (BoxHeight - DrawHeight) / 2,
    DrawWidth, DrawHeight);
end;

function TImage.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

function TImage.WantsDesignFrame: Boolean;
begin
  Result := FPicture.Empty;
end;

function TImage.HintShown: Boolean;
begin
  Result := if FParentShowHint then inherited HintShown else FShowHint;
end;

function TImage.IsShowHintStored: Boolean;
begin
  Result := not FParentShowHint;
end;

procedure TImage.SetShowHint(AValue: Boolean);
begin
  FShowHint := AValue;
  FParentShowHint := False;
end;

initialization
  RegisterFormClasses([TImage], 'Additional');

end.
