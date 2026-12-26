unit ProductForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.FieldPanel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.Buttons,
  BaseDialog;
{$ENDREGION}

type
  TProductForm = class(TBaseDialog)
  published
    Fields: TFieldPanel;
    GoodsHeading: TFieldHeading;
    NameField: TFieldBox;
    NameEdit: TEdit;
    SpecField: TFieldBox;
    SpecEdit: TEdit;
    CodeField: TFieldBox;
    CodeEdit: TEdit;
    CodeButton: TButton;
    ZipField: TFieldBox;
    ZipEdit: TEdit;
    CategoryField: TFieldBox;
    CategoryCombo: TComboBox;
    CategoryButton: TButton;
    PriceHeading: TFieldHeading;
    SellingField: TFieldBox;
    SellingEdit: TEdit;
    SellingLabel: TLabel;
    BuyingField: TFieldBox;
    BuyingEdit: TEdit;
    BuyingLabel: TLabel;
    TaxFreeField: TFieldBox;
    TaxFreeCheck: TCheckBox;
    OtherHeading: TFieldHeading;
    MemoField: TFieldBox;
    MemoEdit: TMemo;
    LoadField: TFieldBox;
    LoadButton: TButton;
    ExportButton: TButton;
  end;

implementation

{$R *.form}

end.
