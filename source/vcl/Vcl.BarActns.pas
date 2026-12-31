/// <summary>Toolbar customization action.</summary>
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
  ///   Action that opens a window to pick and move toolbar items (Delphi's <c>TCustomizeActionBars</c>). The target is
  ///   a <c>TBarContainer</c> holding toolbars: if focus is not there, the only one on the form is used.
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
