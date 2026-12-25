{ asked of Delphi by lumi migrate: what a library without a source declares. Its functions outside of classes and its
  constants cannot be asked for: add those the application uses }
unit VendorBase;

interface

uses
  Vcl.ExtCtrls,
  System.Classes,
  Vcl.StdCtrls;

type
  IVendorSource = interface;
  TChart = class;
  TVendorEdit = class;
  TVendorLook = class;
  TVendorMoneyEdit = class;
  TVendorKind = (vkPlain, vkMoney, vkDate);
  TVendorKinds = set of TVendorKind;
  TVendorRow = record
    Name: string;
    Kind: TVendorKind;
    Size: Double;
  end;
  TVendorRows = array of TVendorRow;
  IVendorSource = interface(IInterface)
    ['{5F0D8C39-8C0B-4B0E-9B1D-0B3B0F1F7A11}']
    // its methods, if it has any, cannot be asked for
  end;
  TChart = class(TCustomPanel)
  public
    constructor Create(AOwner: TComponent); override;
  published
    property View3D: Boolean read FView3D write FView3D default True;
    property Look: TVendorLook read FLook write SetLook;
  end;
  TVendorEdit = class(TCustomEdit)
  public
    constructor Create(AOwner: TComponent); override;
    procedure Clear; override;
  published
    property Kind: TVendorKind read FKind write FKind default vkMoney;
    property Text;
    property ReadOnly default False;
    property OnChange;
  end;
  TVendorLook = class(TPersistent)
  public
    constructor Create(AOwner: TVendorEdit);
  published
    property Size: Integer read FSize write FSize default 9;
    property Note: string read FNote write FNote;
  end;
  TVendorMoneyEdit = class(TVendorEdit)
  published
    property Amount: Currency read FAmount write SetAmount;
  end;

implementation

end.
