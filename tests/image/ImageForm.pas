unit ImageForm;

interface

uses
  Classes, Vcl.Styles, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.FormFile, Vcl.Graphics,
  Vcl.Image.Bridge.Registrar;

type
  { a Delphi component's picture: Vcl.Graphics' TPicture, which file("...") fills too }
  TPictureHolder = class(TComponent)
  private
    FPicture: Vcl.Graphics.TPicture;
    FGlyph: Vcl.Graphics.TBitmap;
    procedure SetGlyph(AValue: Vcl.Graphics.TBitmap);
    procedure SetPicture(AValue: Vcl.Graphics.TPicture);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Picture: Vcl.Graphics.TPicture read FPicture write SetPicture;
    { a Delphi button's Glyph }
    property Glyph: Vcl.Graphics.TBitmap read FGlyph write SetGlyph;
  end;

  TImageForm = class(TForm)
  published
    Fitted: TImage;
    Stretched: TImage;
    Holder: TPictureHolder;
  end;

var
  ImageFormInstance: TImageForm;

implementation

{$R *.form}

constructor TPictureHolder.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPicture := Vcl.Graphics.TPicture.Create;
  FGlyph := Vcl.Graphics.TBitmap.Create;
end;

destructor TPictureHolder.Destroy;
begin
  FPicture.Free;
  FGlyph.Free;
  inherited Destroy;
end;

procedure TPictureHolder.SetGlyph(AValue: Vcl.Graphics.TBitmap);
begin
  FGlyph.Assign(AValue);
end;

procedure TPictureHolder.SetPicture(AValue: Vcl.Graphics.TPicture);
begin
  FPicture.Assign(AValue);
end;

initialization
  RegisterClass(TPictureHolder);

end.