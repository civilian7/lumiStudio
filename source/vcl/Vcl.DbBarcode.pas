/// <summary>
///   Control showing a field value as a barcode (<see cref="TDBBarcode"/>). Split off from Vcl.DbMoreCtrls — barcodes
///   use a native library (lumibarcode.dll), so it is in its own package (vclbarcodedb) and apps using other data
///   controls do not have to ship that DLL.
/// </summary>
unit Vcl.DbBarcode;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Vcl.Barcode,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>Barcode. Encodes the field value into <c>Data</c> and only shows it. If the field is NULL, <c>Data</c> is emptied.</summary>
  /// <remarks>A value that does not fit the standard shows as the ancestor's <c>ErrorText</c>, not an exception.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBBarcode = class(TBarcode)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to show.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

implementation

{$REGION 'TDBBarcode'}

constructor TDBBarcode.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBBarcode.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBBarcode.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Data := FLink.Binding.GetText;
  end
  else
  begin
    Data := '';
  end;
end;

function TDBBarcode.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBBarcode.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBBarcode.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBBarcode.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBBarcode.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBBarcode.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

end.
