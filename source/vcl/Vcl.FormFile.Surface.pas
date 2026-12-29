unit Vcl.FormFile.Surface;

(* What a form file is opened on (TDesignedForm's root) when the host has not the form's class: the IDE's designer,
  the form files' check. A unit of its own: Vcl.WinControls' class helpers must not reach the designer's units, whose
  Left and Width are Single. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, Types, System.UITypes, Vcl.Forms, Vcl.WinForms, Vcl.Base.Graphics, Vcl.Base.Forms, Vcl.WinControls, Vcl.FormFile, Vcl.Mdi, Vcl.Mdi.Background,
  Vcl.ScrollContent, Vcl.Styles, Vcl.Themes, Vcl.Graphics, System.Lang;
{$ENDREGION}

type
  { what stands in for a class the host does not have: a form or a frame, the file does not say which }
  TFormSurface = class(Vcl.Base.Forms.TForm)
  private
    FAlphaBlend: Boolean;
    FFont: Vcl.Graphics.TFont;
    FHelpKeyword: string;
    FOnCanResize: TCanResizeEvent;
    FOnConstrainedResize: TConstrainedResizeEvent;
    FAlphaBlendValue: Byte;
    FBorderIcons: TBorderIcons;
    FBorderWidth: Integer;
    FCaptionBarHeight: Integer;
    FColor: System.UITypes.TColor;
    FColorSet: Boolean;
    FDefaultMonitor: TDefaultMonitor;
    FKeyPreview: Boolean;
    FMdiBackground: TMdiBackground;
    FPadding: TPadding;
    FShowHint: Boolean;
  private
    { kept for the form file }
    FAllowsUnreadInput: Boolean;
    FAutomationId: string;
    FAutoScroll: Boolean;
    FCaptionSettingsSections: TCaptionSettingsSections;
    FDensity: TDensity;
    FGroupName: string;
    FHorzScrollBar: TControlScrollBar;
    FKeyEntry: TKeyEntry;
    FMDIAutoShow: Boolean;
    FMDIOptions: TMdiOptions;
    FOnClose: TCloseEvent;
    FOnMouseDown: Vcl.WinControls.TMouseEvent;
    FOnMouseMove: Vcl.WinControls.TMouseMoveEvent;
    FOnMouseUp: Vcl.WinControls.TMouseEvent;
    FOnValidate: TFormValidateEvent;
    FPrintScale: TPrintScale;
    FStyleSheet: string;
    FTransparentColor: Boolean;
    FTransparentColorValue: System.UITypes.TColor;
    FVertScrollBar: TControlScrollBar;
    FWindowMenuName: string;
    FWindowState: System.UITypes.TWindowState;
    function GetEnterMovesFocus: Boolean;
    procedure SetEnterMovesFocus(AValue: Boolean);
    procedure SetHorzScrollBar(AValue: TControlScrollBar);
    procedure SetVertScrollBar(AValue: TControlScrollBar);
  private
    procedure MdiBackgroundChanged(ASender: TObject);
    function GetMdiBackground: Vcl.Base.Graphics.TPicture;
    function GetMdiBackgroundOpacity: Integer;
    function GetMdiBackgroundSaturation: Integer;
    function GetMdiBackgroundStyle: TMdiBackgroundStyle;
    function MdiArea: TRectF;
    procedure PaddingChanged(ASender: TObject);
    function GetSurfaceColor: System.UITypes.TColor;
    procedure FontChanged(ASender: TObject);
    procedure SetSurfaceFont(AValue: Vcl.Graphics.TFont);
    function IsColorStored: Boolean;
    function IsFontStored: Boolean;
    procedure SetBorderWidth(AValue: Integer);
    procedure SetSurfaceColor(AValue: System.UITypes.TColor);
    procedure SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
    procedure SetMdiBackgroundOpacity(AValue: Integer);
    procedure SetMdiBackgroundSaturation(AValue: Integer);
    procedure SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
    procedure SetPadding(AValue: TPadding);
  protected
    function AlignRect: TRectF; override;
    procedure FormStyleChanged(AOld: TFormStyle); override;
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function EdgeWidth: Integer; override;
    { Color, when it was set: the surface is painted as the form will be }
    function OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean; override;
    function HintShown: Boolean; override;
    { what the children have on the form that runs, they have here }
    function FontForChildren: TPersistent; override;
    function FormFontForChildren: TPersistent; override;
    { a TFramelessForm's (TFramelessSurface) }
    property CaptionBarHeight: Integer read FCaptionBarHeight write FCaptionBarHeight default 34;
  published
    { Delphi's form properties a form file may set: kept, the design surface does nothing with them }
    property BorderIcons: TBorderIcons read FBorderIcons write FBorderIcons default [biSystemMenu, biMinimize, biMaximize];
    property KeyPreview: Boolean read FKeyPreview write FKeyPreview default False;
    property AlphaBlend: Boolean read FAlphaBlend write FAlphaBlend default False;
    property AlphaBlendValue: Byte read FAlphaBlendValue write FAlphaBlendValue default 255;
    property DefaultMonitor: TDefaultMonitor read FDefaultMonitor write FDefaultMonitor default dmActiveForm;
    property ShowHint: Boolean read FShowHint write FShowHint default False;
    property HelpKeyword: string read FHelpKeyword write FHelpKeyword;
    property OnCanResize: TCanResizeEvent read FOnCanResize write FOnCanResize;
    property OnConstrainedResize: TConstrainedResizeEvent read FOnConstrainedResize write FOnConstrainedResize;
    { The rest of what Vcl.Forms.TCustomForm publishes: one that is missing here is LUMI1002 in the designer and in the
      form check though the application builds (tests\vcl\delphinames\FormSurfaceTests compares the two). The surface
      does not scroll: a scrolled child's Left and Top are where it is seen, and would be saved so. What lies beyond the
      form is selected in the structure view or with Tab, or the form is made larger }
    property AutoScroll: Boolean read FAutoScroll write FAutoScroll default False;
    property HorzScrollBar: TControlScrollBar read FHorzScrollBar write SetHorzScrollBar;
    property VertScrollBar: TControlScrollBar read FVertScrollBar write SetVertScrollBar;
    property WindowMenuName: string read FWindowMenuName write FWindowMenuName;
    property MDIOptions: TMdiOptions read FMDIOptions write FMDIOptions default [mdoIconsFollowResize];
    property MDIAutoShow: Boolean read FMDIAutoShow write FMDIAutoShow default True;
    property AutomationId: string read FAutomationId write FAutomationId;
    property TransparentColor: Boolean read FTransparentColor write FTransparentColor default False;
    property TransparentColorValue: System.UITypes.TColor read FTransparentColorValue write FTransparentColorValue
      default TColorRec.Black;
    property WindowState: System.UITypes.TWindowState read FWindowState write FWindowState default wsNormal;
    property CaptionSettingsSections: TCaptionSettingsSections read FCaptionSettingsSections write FCaptionSettingsSections
      default [cssThemes, cssLanguages, cssSettings];
    property Density: TDensity read FDensity write FDensity default cdDefault;
    property KeyEntry: TKeyEntry read FKeyEntry write FKeyEntry default keApplication;
    property EnterMovesFocus: Boolean read GetEnterMovesFocus write SetEnterMovesFocus stored False;
    property PrintScale: TPrintScale read FPrintScale write FPrintScale default poProportional;
    property AllowsUnreadInput: Boolean read FAllowsUnreadInput write FAllowsUnreadInput default False;
    property GroupName: string read FGroupName write FGroupName;
    property StyleSheet: string read FStyleSheet write FStyleSheet;
    property OnValidate: TFormValidateEvent read FOnValidate write FOnValidate;
    { the platform's form has these with other parameters: the handler the designer writes must be Vcl.Forms' }
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnMouseDown: Vcl.WinControls.TMouseEvent read FOnMouseDown write FOnMouseDown;
    property OnMouseMove: Vcl.WinControls.TMouseMoveEvent read FOnMouseMove write FOnMouseMove;
    property OnMouseUp: Vcl.WinControls.TMouseEvent read FOnMouseUp write FOnMouseUp;
    { this one shows: the space around the aligned children }
    property BorderWidth: Integer read FBorderWidth write SetBorderWidth default 0;
    { this one }
    property Padding: TPadding read FPadding write SetPadding;
    { and this one }
    property Color: System.UITypes.TColor read GetSurfaceColor write SetSurfaceColor stored IsColorStored;
    { and this: the controls without a font of their own have it }
    property Font: Vcl.Graphics.TFont read FFont write SetSurfaceFont stored IsFontStored;
    { an MDI main form's (Vcl.Forms): shown where the area of its children will be }
    property MDIBackground: Vcl.Base.Graphics.TPicture read GetMdiBackground write SetMdiBackground;
    property MDIBackgroundStyle: TMdiBackgroundStyle read GetMdiBackgroundStyle write SetMdiBackgroundStyle default mdbTile;
    property MDIBackgroundSaturation: Integer read GetMdiBackgroundSaturation write SetMdiBackgroundSaturation default 100;
    property MDIBackgroundOpacity: Integer read GetMdiBackgroundOpacity write SetMdiBackgroundOpacity default 100;
  end;
  TFormSurfaceClass = class of TFormSurface;
  TFrameSurface = class(TFormSurface)
  published
    property Padding;
  end;
  TFramelessSurface = class(TFormSurface)
  published
    property CaptionBarHeight;
  end;

{ the file, or one of its base forms', sets Padding }
function NeedsFrameSurface(const AText: string; const ABaseTexts: array of string): Boolean;
{ the same for CaptionBarHeight: a TFramelessForm's file }
function NeedsFramelessSurface(const AText: string; const ABaseTexts: array of string): Boolean;

implementation

{ ---- TFormSurface ---- }

constructor TFormSurface.Create(AOwner: TComponent);
begin
  FFont := Vcl.Graphics.TFont.Create;
  FFont.Name := SLang('system.font');
  FFont.OnChange := FontChanged;
  FPadding := TPadding.Create;
  FMdiBackground := TMdiBackground.Create;
  FAlphaBlendValue := 255;
  FCaptionBarHeight := 34;
  FDefaultMonitor := dmActiveForm;
  FHorzScrollBar := TControlScrollBar.Create(nil, False);
  FVertScrollBar := TControlScrollBar.Create(nil, True);
  FMDIOptions := [mdoIconsFollowResize];
  FMDIAutoShow := True;
  FCaptionSettingsSections := [cssThemes, cssLanguages, cssSettings];
  FPrintScale := poProportional;
  FTransparentColorValue := TColorRec.Black;
  inherited Create(AOwner);
  FPadding.OnChange := PaddingChanged;
  FMdiBackground.OnChange := MdiBackgroundChanged;
end;

destructor TFormSurface.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FMdiBackground);
  FreeAndNil(FPadding);
  FreeAndNil(FVertScrollBar);
  FreeAndNil(FHorzScrollBar);
  FreeAndNil(FFont);
end;

{ as TCustomWinForm.IsFontOwn: what a new form has is not written }
function TFormSurface.IsFontStored: Boolean;
begin
  Result := not (SameText(FFont.Name, SLang('system.font')) and (FFont.Size = 9) and (FFont.Style = []) and
    (FFont.Color = clWindowText) and (FFont.Charset = 1 { DEFAULT_CHARSET }) and (FFont.Pitch = fpDefault) and
    (FFont.Orientation = 0) and (FFont.Quality = fqDefault));
end;

procedure TFormSurface.FontChanged(ASender: TObject);
begin
  TellChildrenFont;
  Invalidate;
end;

procedure TFormSurface.SetSurfaceFont(AValue: Vcl.Graphics.TFont);
begin
  FFont.Assign(AValue);
end;

function TFormSurface.FontForChildren: TPersistent;
begin
  Result := FFont;
end;

function TFormSurface.FormFontForChildren: TPersistent;
begin
  Result := if IsFontStored then FFont else nil;
end;

procedure TFormSurface.SetHorzScrollBar(AValue: TControlScrollBar);
begin
  FHorzScrollBar.Assign(AValue);
end;

procedure TFormSurface.SetVertScrollBar(AValue: TControlScrollBar);
begin
  FVertScrollBar.Assign(AValue);
end;

{ as TCustomForm's: another way to say KeyEntry, which is what is written }
function TFormSurface.GetEnterMovesFocus: Boolean;
begin
  Result := FKeyEntry = keOn;
end;

procedure TFormSurface.SetEnterMovesFocus(AValue: Boolean);
begin
  FKeyEntry := if AValue then keOn else keOff;
end;

procedure TFormSurface.MdiBackgroundChanged(ASender: TObject);
begin
  if FormStyle = fsMDIForm then
    Invalidate;
end;

function TFormSurface.GetMdiBackground: Vcl.Base.Graphics.TPicture;
begin
  Result := FMdiBackground.Picture;
end;

procedure TFormSurface.SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
begin
  FMdiBackground.Picture := AValue;
end;

function TFormSurface.GetMdiBackgroundStyle: TMdiBackgroundStyle;
begin
  Result := FMdiBackground.Style;
end;

procedure TFormSurface.SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
begin
  FMdiBackground.Style := AValue;
end;

function TFormSurface.GetMdiBackgroundSaturation: Integer;
begin
  Result := FMdiBackground.Saturation;
end;

procedure TFormSurface.SetMdiBackgroundSaturation(AValue: Integer);
begin
  FMdiBackground.Saturation := AValue;
end;

function TFormSurface.GetMdiBackgroundOpacity: Integer;
begin
  Result := FMdiBackground.Opacity;
end;

procedure TFormSurface.SetMdiBackgroundOpacity(AValue: Integer);
begin
  FMdiBackground.Opacity := AValue;
end;

procedure TFormSurface.FormStyleChanged(AOld: TFormStyle);
begin
  inherited;
  if not FMdiBackground.Picture.Empty then
    Invalidate;
end;

{ what the controls aligned to its edges leave: TMdiClient, aligned alClient, takes it when the form runs }
function TFormSurface.MdiArea: TRectF;
begin
  Result := AlignRect;
  for var I := 0 to ControlCount - 1 do
  begin
    var Child := Controls[I];
    if not Child.Visible then
      Continue;
    case Child.Align of
      alTop: if Child.Top + Child.Height > Result.Top then Result.Top := Child.Top + Child.Height;
      alBottom: if Child.Top < Result.Bottom then Result.Bottom := Child.Top;
      alLeft: if Child.Left + Child.Width > Result.Left then Result.Left := Child.Left + Child.Width;
      alRight: if Child.Left < Result.Right then Result.Right := Child.Left;
    end;
  end;
end;

procedure TFormSurface.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
begin
  inherited;
  if (FormStyle <> fsMDIForm) or FMdiBackground.Picture.Empty then
    Exit;
  var Area := MdiArea;
  Area.Offset(ACanvas.OriginX, ACanvas.OriginY);
  FMdiBackground.Paint(ACanvas.Target, ACanvas.TargetGeneration, Area);
end;

procedure TFormSurface.PaddingChanged(ASender: TObject);
begin
  LayoutChildren;
  Invalidate;
end;

function TFormSurface.EdgeWidth: Integer;
begin
  Result := FBorderWidth;
end;

function TFormSurface.HintShown: Boolean;
begin
  Result := FShowHint;
end;

function TFormSurface.IsColorStored: Boolean;
begin
  Result := FColorSet;
end;

function TFormSurface.GetSurfaceColor: System.UITypes.TColor;
begin
  Result := if FColorSet then FColor else ColorForChildren;
end;

procedure TFormSurface.SetSurfaceColor(AValue: System.UITypes.TColor);
begin
  FColorSet := (AValue <> TColorRec.SysNone) and (AValue <> TColorRec.SysDefault);
  ColorSetByProgram(Vcl.Styles.spBackground, FColorSet);
  FColor := AValue;
  Invalidate;
  TellChildrenColor;
end;

function TFormSurface.OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean;
begin
  { its own Style goes over Color, the style sheets do not }
  Result := FColorSet and not OwnStyleHasBackground;
  AColor := if Result then StyleColorOfColor(FColor) else Default(Vcl.Styles.TStyleColor);
end;

procedure TFormSurface.SetBorderWidth(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if FBorderWidth = AValue then
    Exit;
  FBorderWidth := AValue;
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
  Result.Inflate(-FBorderWidth, -FBorderWidth);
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

function NeedsFramelessSurface(const AText: string; const ABaseTexts: array of string): Boolean;
begin
  Result := FormFileSetsRoot(AText, 'CaptionBarHeight');
  for var BaseText in ABaseTexts do
    Result := Result or FormFileSetsRoot(BaseText, 'CaptionBarHeight');
end;

end.
