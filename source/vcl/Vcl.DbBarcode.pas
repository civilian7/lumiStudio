/// <summary>
///   필드 값을 바코드로 보여 주는 컨트롤(<see cref="TDbBarcode"/>). Vcl.DbMoreCtrls 에서 떼어 왔다 — 바코드는
///   네이티브 라이브러리(lumibarcode.dll)를 쓰므로 자기 패키지(vclbarcodedb)에 두어, 다른 데이터 컨트롤을 쓰는 앱이
///   그 DLL 을 함께 싣지 않게.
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
  /// <summary>바코드. 필드 값을 <c>Data</c> 로 인코딩해 <b>보여 주기만</b> 한다. 필드가 NULL 이면 <c>Data</c> 를 비운다.</summary>
  /// <remarks>규격에 맞지 않는 값은 예외가 아니라 조상의 <c>ErrorText</c> 로 드러난다.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbBarcode = class(TBarcode)
  strict private
    FLink: TDbFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>보여 줄 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

implementation

{$REGION 'TDbBarcode'}

constructor TDbBarcode.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbBarcode.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbBarcode.DataChange(ASender: TObject);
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

function TDbBarcode.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbBarcode.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbBarcode.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbBarcode.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbBarcode.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbBarcode.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

end.
