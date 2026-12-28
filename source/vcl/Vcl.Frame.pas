/// <summary>
///   SC 프레임 베이스 클래스. VCL TWinFrame 기반 — IDE 디자이너로 시각 설계 가능하며,
///   테마/언어에 자동 연동됩니다.
/// </summary>
/// <remarks>
///   File > New > Other 의 "SC Frame" 위저드가 이 클래스를 상속하는 프레임을 생성합니다.
///   프레임에 올린 SC 컨트롤은 전역 테마를 자동 추종하고, 프레임 자체 배경/폰트도
///   테마 변경 시 갱신됩니다.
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
  ///   모든 SC 프레임의 베이스 클래스. TWinFrame 기반(.dfm 쌍을 가지는 디자인 가능 모듈).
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
    /// <summary>언어 변경 시 호출. 서브클래스에서 텍스트 갱신.</summary>
    procedure ApplyLanguage; virtual;
    /// <summary>IThemeObserver — 테마 변경 시 호출.</summary>
    procedure ThemeChanged; virtual;
  public
    destructor Destroy; override;

    { UI work from any thread, tied to this frame's life (Vcl.UiThread): a value wanted back from the UI -
      RunOnUiAndWait, else RunOnUi; long work - RunInBackground (its AWork may use the frame: freed, it waits for it) }
    procedure RunOnUi(const AProc: TProc);
    function RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
    procedure RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc = nil;
      const AError: TProc<Exception> = nil);

    /// <summary>현재 테마를 프레임에 적용합니다.</summary>
    procedure ApplyTheme; virtual;
    procedure ParentColorChanged; override;
  published
    /// <summary>
    ///   프레임의 바탕. 정하지 않은 프레임은 비쳐 보인다 — 읽으면 그 자리에 보이는 색이다. 정하면 그 색으로 칠하고 테마가
    ///   바뀌어도 그대로다(<c>clBtnFace</c>·<c>clWindow</c> 같은 시스템 색은 테마의 것). <c>clDefault</c> 는 되돌린다.
    /// </summary>
    property Color: TColor read GetFrameColor write SetFrameColor stored IsColorStored;
    /// <summary>
    ///   프레임의 글꼴. 정하면 글꼴을 정하지 않은 자식이 모두 이 글꼴이 된다. 정하지 않은 프레임은 놓인 폼의 글꼴을 따르고 폼 파일에
    ///   적히지 않는다.
    /// </summary>
    property Font stored IsFrameFontStored;
  end;

  /// <summary>TFrame 또는 그 하위 클래스를 참조하는 클래스 참조 타입입니다.</summary>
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
