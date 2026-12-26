unit WasteForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.FieldPanel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  BaseDialog;
{$ENDREGION}

type
  TWasteForm = class(TBaseDialog)
  published
    Fields: TFieldPanel;
    ProductField: TFieldBox;
    ProductCombo: TComboBox;
    DayField: TFieldBox;
    DayPicker: TDateTimePicker;
    ReasonField: TFieldBox;
    ReasonCombo: TComboBox;
    WayCombo: TComboBox;
    QuantityField: TFieldBox;
    QuantityEdit: TEdit;
    LeftLabel: TLabel;
    MemoField: TFieldBox;
    MemoEdit: TEdit;
  end;

implementation

{$R *.form}

end.
