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

resourcestring
  SReportTitle = 'title';

const
  ReportTexts: array[0..1] of string = (SReportTitle, SShopClosed);
  ReportWide: WideString = 'wide report';

procedure TReportForm.AfterConstruction;
begin
  inherited AfterConstruction;
  Inc(ShopVisits);
  Caption := Caption + ': ' + ResourceText(TReportForm, 'LAYOUT');
end;

initialization
  ShopReportTexts := ReportTexts[0] + ' ' + ReportTexts[1] + ' ' + ReportWide;

end.
