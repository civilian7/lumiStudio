/// <summary>툴바 사용자 지정 액션.</summary>
unit Vcl.BarActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>
  ///   툴바의 항목을 고르고 옮기는 창을 여는 액션(델파이의 <c>TCustomizeActionBars</c>). 대상은 툴바를 담은
  ///   <c>TBarContainer</c> — 포커스가 거기 없으면 폼에 하나뿐인 것을 쓴다.
  /// </summary>
  TBarCustomizeAction = class(TControlAction)
  protected
    function TargetClass: TControlClass; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.BarContainer,
  Vcl.BarCustomize;
{$ENDREGION}

constructor TBarCustomizeAction.Create(AOwner: TComponent);
begin
  inherited;
  ApplyDefaultCaption(Self, '', SLangDef('action.bar.customize', '툴바 사용자 지정...'));
  ApplyDefaultIcon(Self, '', 'settings');
end;

function TBarCustomizeAction.TargetClass: TControlClass;
begin
  Result := TBarContainer;
end;

procedure TBarCustomizeAction.ExecuteTarget(Target: TObject);
begin
  var Container := ResolveTarget(Target);
  if Assigned(Container) then
    TBarCustomizeDialog.Execute(TBarContainer(Container));
end;

end.
