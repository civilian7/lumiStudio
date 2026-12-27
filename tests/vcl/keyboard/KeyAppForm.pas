{ extends the base form and follows the program and not the form it extends }
unit KeyAppForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Edit,
  KeyBaseForm;
{$ENDREGION}

type
  TKeyAppForm = class(TKeyBaseForm)
  end;

implementation

{$R *.form}

end.
