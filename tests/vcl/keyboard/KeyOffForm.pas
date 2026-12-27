{ extends the base form and turns it off again }
unit KeyOffForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Edit,
  KeyBaseForm;
{$ENDREGION}

type
  TKeyOffForm = class(TKeyBaseForm)
  end;

implementation

{$R *.form}

end.
