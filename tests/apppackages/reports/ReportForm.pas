unit ReportForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms;
{$ENDREGION}

type
  TReportForm = class(TForm)
  public
    procedure AfterConstruction; override;
  end;

implementation

{$REGION 'uses'}
uses
  Shop.Core;
{$ENDREGION}

{$R *.form}

procedure TReportForm.AfterConstruction;
begin
  inherited AfterConstruction;
  Inc(ShopVisits);
  Caption := Caption + ': ' + ResourceText(TReportForm, 'LAYOUT');
end;

end.
