unit WasteMoreForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.FieldPanel,
  Vcl.Edit,
  BaseDialog,
  WasteForm;
{$ENDREGION}

type
  { adds a field between those of its base form, and one behind them }
  TWasteMoreForm = class(TWasteForm)
  published
    PlaceField: TFieldBox;
    PlaceEdit: TEdit;
    CheckedField: TFieldBox;
    CheckedEdit: TEdit;
  end;

implementation

{$R *.form}

end.
