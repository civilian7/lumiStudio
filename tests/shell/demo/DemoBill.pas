unit DemoBill;

{ A screen of the demo: a plain frame. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Labels;
{$ENDREGION}

type
  { a plain frame }
  TBillScreen = class(TWinFrame)
    TitleLabel: TLabel;
  public
    constructor Create(AOwner: TComponent); override;
  end;

implementation

{$R *.form}

constructor TBillScreen.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := '수납';
end;

end.
