{ extends the base form and says nothing about KeyEntry }
unit KeyOnForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Edit,
  KeyBaseForm;
{$ENDREGION}

type
  TKeyOnForm = class(TKeyBaseForm)
  published
    NameEdit: TEdit;
  end;

implementation

{$R *.form}

end.
