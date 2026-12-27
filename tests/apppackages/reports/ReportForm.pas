unit ReportForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Base.StdCtrls;
{$ENDREGION}

type
  TReportForm = class(TForm)
    Logo: TImage;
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
