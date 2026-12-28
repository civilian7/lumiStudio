unit OrderForms;

{ a form as an ActiveX control: every kind of member a container can use }

interface

uses
  SysUtils, Classes, Vcl.Base.Forms, Vcl.Edit, Vcl.AxCtrls;

type
  TOrderForm = class(TForm)
  private
    FTotal: Currency;
    FDueDate: TDateTime;
    FIsUrgent: Boolean;
    function GetCustomer: string;
    procedure SetCustomer(const AValue: string);
    function GetSizeText: string;
  published
    CustomerEdit: TEdit;
    NoteEdit: TEdit;
  public
    [OleMember(1)] function Add(ACount: Integer; APrice: Double; const AName: string): Double;
    [OleMember(2)] procedure Refuse(const AReason: string);
    [OleMember(3)] property Customer: string read GetCustomer write SetCustomer;
    [OleMember(4)] property Total: Currency read FTotal write FTotal;
    [OleMember(5)] property DueDate: TDateTime read FDueDate write FDueDate;
    [OleMember(6)] property IsUrgent: Boolean read FIsUrgent write FIsUrgent;
    [OleMember(7)] property SizeText: string read GetSizeText;
    [OleMember(8)] function Echo(const AValue: Variant): Variant;
    [OleEvent(1)] procedure Added(ACount: Integer; const AName: string);
  end;

const
  OrderFormClass = '{7B0B8C52-5C0E-4F0B-9E55-2C6A3D1F4A10}';

implementation

{$R *.form}

function TOrderForm.GetCustomer: string;
begin
  Result := CustomerEdit.Text;
end;

procedure TOrderForm.SetCustomer(const AValue: string);
begin
  CustomerEdit.Text := AValue;
end;

function TOrderForm.GetSizeText: string;
begin
  Result := Format('%.0f x %.0f', [Width, Height]);
end;

function TOrderForm.Add(ACount: Integer; APrice: Double; const AName: string): Double;
begin
  Result := ACount * APrice;
  FTotal := FTotal + Result;
  Added(ACount, AName);
end;

procedure TOrderForm.Refuse(const AReason: string);
begin
  raise EArgumentException.Create('refused: ' + AReason);
end;

function TOrderForm.Echo(const AValue: Variant): Variant;
begin
  Result := AValue;
end;

procedure TOrderForm.Added(ACount: Integer; const AName: string);
begin
  FireOleEvent(Self, 1, [ACount, AName]);
end;

initialization
  RegisterActiveForm(TOrderForm, OrderFormClass, 'Orders');

end.
