unit Vcl.FormFile.Surface;

(* What a form file is opened on (TDesignedForm's root) when the host has not the form's class: the IDE's designer,
  the form files' check. A unit of its own: Vcl.WinControls' class helpers must not reach the designer's units, whose
  Left and Width are Single. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, Types, System.UITypes, Vcl.Base.Forms, Vcl.WinControls, Vcl.FormFile;
{$ENDREGION}

type
  { what stands in for a class the host does not have. A frame publishes Padding and a form does not, and the file does
    not say which it is: one that sets Padding is opened on TFrameSurface, the others' inspector does not offer it.
    That a form's file sets it is told by the application's build, which has the class }
  TFormSurface = class(Vcl.Base.Forms.TForm)
  private
    FAlphaBlend: Boolean;
    FAlphaBlendValue: Byte;
    FBorderIcons: TBorderIcons;
    FKeyPreview: Boolean;
    FPadding: TPadding;
    procedure PaddingChanged(ASender: TObject);
    procedure SetPadding(AValue: TPadding);
  protected
    function AlignRect: TRectF; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Padding: TPadding read FPadding write SetPadding;
  published
    { Delphi's form properties a form file may set: kept, the design surface does nothing with them }
    property BorderIcons: TBorderIcons read FBorderIcons write FBorderIcons default [biSystemMenu, biMinimize, biMaximize];
    property KeyPreview: Boolean read FKeyPreview write FKeyPreview default False;
    property AlphaBlend: Boolean read FAlphaBlend write FAlphaBlend default False;
    property AlphaBlendValue: Byte read FAlphaBlendValue write FAlphaBlendValue default 255;
  end;
  TFormSurfaceClass = class of TFormSurface;
  TFrameSurface = class(TFormSurface)
  published
    property Padding;
  end;

{ the file, or one of its base forms', sets Padding }
function NeedsFrameSurface(const AText: string; const ABaseTexts: array of string): Boolean;

implementation

{ ---- TFormSurface ---- }

constructor TFormSurface.Create(AOwner: TComponent);
begin
  FPadding := TPadding.Create;
  FAlphaBlendValue := 255;
  inherited Create(AOwner);
  FPadding.OnChange := PaddingChanged;
end;

destructor TFormSurface.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FPadding);
end;

procedure TFormSurface.PaddingChanged(ASender: TObject);
begin
  LayoutChildren;
  Invalidate;
end;

procedure TFormSurface.SetPadding(AValue: TPadding);
begin
  FPadding.Assign(AValue);
end;

function TFormSurface.AlignRect: TRectF;
begin
  Result := inherited AlignRect;
  if Assigned(FPadding) then
  begin
    Result.Left := Result.Left + FPadding.Left;
    Result.Top := Result.Top + FPadding.Top;
    Result.Right := Result.Right - FPadding.Right;
    Result.Bottom := Result.Bottom - FPadding.Bottom;
  end;
end;

function NeedsFrameSurface(const AText: string; const ABaseTexts: array of string): Boolean;
begin
  Result := FormFileSetsRoot(AText, 'Padding');
  for var BaseText in ABaseTexts do
    Result := Result or FormFileSetsRoot(BaseText, 'Padding');
end;

end.
