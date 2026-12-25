unit VendorBase;
interface
uses System.Classes, System.SysUtils, System.Types, Vcl.Controls, Vcl.Graphics, Vcl.StdCtrls, Vcl.ExtCtrls;
type
  TVendorKind = (vkPlain, vkMoney, vkDate);
  TVendorKinds = set of TVendorKind;
  TVendorRow = record
    Name: string;
    Kind: TVendorKind;
    Size: Double;
  end;
  TVendorRows = array of TVendorRow;
  TVendorEdit = class(TCustomEdit)
  private
    FKind: TVendorKind;
    function GetAmount: Currency;
    procedure SetAmount(const AValue: Currency);
  protected
    property Amount: Currency read GetAmount write SetAmount;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Clear; override;
  published
    property Kind: TVendorKind read FKind write FKind default vkMoney;
    property Text;
    property ReadOnly;
    property OnChange;
  end;
  TVendorMoneyEdit = class(TVendorEdit)
  published
    property Amount;
  end;
  { a part of a control }
  TVendorLook = class(TPersistent)
  private
    FSize: Integer;
    FNote: string;
  public
    constructor Create(AOwner: TVendorEdit);
  published
    property Size: Integer read FSize write FSize default 9;
    property Note: string read FNote write FNote;
  end;
  { the platform has a class of this name }
  TChart = class(TCustomPanel)
  private
    FLook: TVendorLook;
    FView3D: Boolean;
    procedure SetLook(const AValue: TVendorLook);
  public
    constructor Create(AOwner: TComponent); override;
  published
    property View3D: Boolean read FView3D write FView3D default True;
    property Look: TVendorLook read FLook write SetLook;
  end;
  IVendorSource = interface
    ['{5F0D8C39-8C0B-4B0E-9B1D-0B3B0F1F7A11}']
    function Next: Boolean;
  end;
function VendorSum(const AText: string; ACount: Integer): Currency;
implementation
constructor TVendorLook.Create(AOwner: TVendorEdit); begin inherited Create; FSize := 9; end;
constructor TChart.Create(AOwner: TComponent); begin inherited; FView3D := True; FLook := TVendorLook.Create(nil); end;
procedure TChart.SetLook(const AValue: TVendorLook); begin FLook.Assign(AValue); end;
constructor TVendorEdit.Create(AOwner: TComponent); begin inherited; FKind := vkMoney; end;
procedure TVendorEdit.Clear; begin inherited; end;
function TVendorEdit.GetAmount: Currency; begin Result := StrToCurrDef(Text, 0); end;
procedure TVendorEdit.SetAmount(const AValue: Currency); begin Text := CurrToStr(AValue); end;
function VendorSum(const AText: string; ACount: Integer): Currency; begin Result := Length(AText) * ACount; end;
end.
