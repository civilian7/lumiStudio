/// <summary>
///   Platform frame base class. Based on VCL TWinFrame - can be designed visually in the IDE designer and follows the theme
///   and language automatically.
/// </summary>
/// <remarks>
///   The platform's frame wizard in File > New > Other creates frames that inherit this class.
///   Platform controls placed on the frame follow the global theme automatically, and the frame's own background and font are
///   updated on theme changes too.
/// </remarks>
unit Vcl.Frame;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Async,
  Vcl.UiThread,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.Themes;
{$ENDREGION}

type
  /// <summary>
  ///   Base class of all platform frames. Based on TWinFrame (a designable module with a form file).
  /// </summary>
  TFrame = class(TWinFrame, ILanguage, IThemeObserver)
  private
    FUiCalls: TUiCalls;
    { Color was set: the frame is painted with it, and the theme does not take it back }
    FColorSet: Boolean;
    FTakingTheme: Boolean;
    { ParentColor was set to True, not only born so }
    FTakesParentColor: Boolean;
    procedure ApplyFrameTheme;
    function  GetFrameColor: TColor;
    procedure SetFrameColor(AValue: TColor);
    function  IsColorStored: Boolean;
    function  IsFrameFontStored: Boolean;
  protected
    function  StartsFormFont: Boolean; override;
    procedure ColorAssigned(AValue: TColor); override;
    function  CountsAsColor(AValue: TColor): Boolean; override;
    procedure SetParentColor(AValue: Boolean); override;
    function  PaintsColor: Boolean; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure InitializeNewFrame; override;
    /// <summary>Called on language change. Subclasses refresh their texts.</summary>
    procedure ApplyLanguage; virtual;
    /// <summary>IThemeObserver - called on theme change.</summary>
    procedure ThemeChanged; virtual;
  public
    destructor Destroy; override;

    { UI work from any thread, tied to this frame's life (Vcl.UiThread): a value wanted back from the UI -
      RunOnUiAndWait, else RunOnUi; long work - RunInBackground (its AWork may use the frame: freed, it waits for it) }
    procedure RunOnUi(const AProc: TProc);
    function RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
    procedure RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc = nil;
      const AError: TProc<Exception> = nil);

    /// <summary>Applies the current theme to the frame.</summary>
    procedure ApplyTheme; virtual;
    procedure ParentColorChanged; override;
  published
    /// <summary>
    ///   Background of the frame. A frame that has not set it shows through - reading gives the color seen there. If
    ///   set, it paints in that color and stays when the theme changes (system colors such as <c>clBtnFace</c> and
    ///   <c>clWindow</c> are the theme's). <c>clDefault</c> reverts.
    /// </summary>
    property Color: TColor read GetFrameColor write SetFrameColor stored IsColorStored;
    /// <summary>
    ///   Font of the frame. If set, all children that have not set a font take this one. A frame that has not set it
    ///   follows the font of the form it is on and is not written to the form file.
    /// </summary>
    property Font stored IsFrameFontStored;
  end;

  /// <summary>Class reference type that refers to TFrame or its subclasses.</summary>
  TFrameClass = class of TFrame;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TFrame'}
procedure TFrame.InitializeNewFrame;
begin
  inherited;
  FUiCalls := TUiCalls.Create(ClassName);
  GiveFont(SLang('system.font'), 9);
  ApplyFrameTheme;
  RegisterThemeObserver(Self);
end;

destructor TFrame.Destroy;
begin
  if Assigned(FUiCalls) then
    FUiCalls.Shutdown;
  UnregisterThemeObserver(Self);
  FreeAndNil(FUiCalls);
  inherited;
end;

procedure TFrame.RunOnUi(const AProc: TProc);
begin
  FUiCalls.RunOnUi(AProc);
end;

function TFrame.RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
begin
  Result := FUiCalls.RunOnUiAndWait<T>(AFunc, ADefault);
end;

procedure TFrame.RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc;
  const AError: TProc<Exception>);
begin
  FUiCalls.RunInBackground(AWork, ADone, AError);
end;

procedure TFrame.ApplyFrameTheme;
begin
  if not FColorSet and not FTakesParentColor then
  begin
    FTakingTheme := True;
    try
      inherited Color := Theme('bg');
    finally
      FTakingTheme := False;
    end;
  end;
  if not IsFontOwn and not FontIsTaken then
  begin
    GiveFontColor(Theme('text'));
  end;
end;

procedure TFrame.ColorAssigned(AValue: TColor);
begin
  inherited;
  if FTakingTheme then
  begin
    Exit;
  end;

  FTakesParentColor := False;
  if not FColorSet then
  begin
    { 테마 색과 같은 값을 정해도 정한 것이다 — 조상은 값이 그대로면 아무것도 하지 않는다 }
    FColorSet := True;
    Invalidate;
    TellChildrenColor;
  end;
end;

function TFrame.CountsAsColor(AValue: TColor): Boolean;
begin
  Result := not FTakingTheme and inherited CountsAsColor(AValue);
end;

procedure TFrame.SetParentColor(AValue: Boolean);
begin
  if AValue then
  begin
    FColorSet := False;
  end;
  FTakesParentColor := AValue;
  inherited;
  Invalidate;
end;

procedure TFrame.ParentColorChanged;
begin
  inherited;
  { 정하지 않은 프레임은 비쳐 보인다 — 자식에게는 부모의 색이 바뀐 것이다 }
  if not FColorSet then
  begin
    TellChildrenColor;
  end;
end;

function TFrame.PaintsColor: Boolean;
begin
  Result := FColorSet;
end;

function TFrame.IsFrameFontStored: Boolean;
begin
  Result := IsFontOwn or KeepsOwnFont;
end;

function TFrame.StartsFormFont: Boolean;
begin
  Result := IsFontOwn;
end;

function TFrame.IsColorStored: Boolean;
begin
  Result := FColorSet;
end;

function TFrame.GetFrameColor: TColor;
begin
  Result := if FColorSet or not Assigned(Parent) then inherited Color else ColorForChildren;
end;

procedure TFrame.SetFrameColor(AValue: TColor);
begin
  if (AValue <> clDefault) and (AValue <> clNone) then
  begin
    inherited Color := AValue;
    Exit;
  end;
  FColorSet := False;
  ApplyFrameTheme;
  TellChildrenColor;
  Invalidate;
end;

procedure TFrame.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

procedure TFrame.ApplyTheme;
begin
  ApplyFrameTheme;
end;

procedure TFrame.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  { Tab 키로 자식 컨트롤 순회 가능하도록 }
  AParams.ExStyle := AParams.ExStyle or WS_EX_CONTROLPARENT;
end;

procedure TFrame.ThemeChanged;
begin
  ApplyFrameTheme;
  Invalidate;
end;
{$ENDREGION}

end.
