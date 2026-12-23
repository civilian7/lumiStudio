unit JsonSample;

{ What Insight.JsonTypes makes of InsightTest's SampleJson, as it is (the test compares them, then reads the JSON into
  these types) }

interface

uses
  System.JsonMapper;

type
  TOrderImage = record
    [JsonName('url')] Url: string;
    [JsonName('size')] Size: TArray<Integer>;
  end;

  TOrderAddress = record
    [JsonName('city')] City: string;
  end;

  TOrderCustomer = record
    [JsonName('name')] Name: string;
    [JsonName('address')] Address: TOrderAddress;
  end;

  TOrderSupplierAddress = record
    [JsonName('zip')] Zip: string;
  end;

  TOrderSupplier = record
    [JsonName('name')] Name: string;
    [JsonName('address')] Address: TOrderSupplierAddress;
  end;

  TOrderItem = record
    [JsonName('sku')] Sku: string;
    [JsonName('price')] Price: Double;
    [JsonName('shipped')] Shipped: TDateTime;
  end;

  TOrder = record
    [JsonName('id')] Id: Int64;
    [JsonName('order_no')] OrderNo: string;
    [JsonName('type')] OrderType: string;
    [JsonName('total')] Total: Integer;
    [JsonName('paid')] Paid: Boolean;
    [JsonName('created')] Created: TDateTime;
    [JsonName('due')] Due: string;
    [JsonName('memo')] Memo: string; // null
    [JsonName('tags')] Tags: TArray<string>; // []
    [JsonName('주소')] Field10: string;
    [JsonName('image')] Image: TOrderImage;
    [JsonName('grid')] Grid: TArray<TArray<Integer>>;
    [JsonName('customer')] Customer: TOrderCustomer;
    [JsonName('supplier')] Supplier: TOrderSupplier;
    [JsonName('items')] Items: TArray<TOrderItem>;
    // 'odd': mixed
    [JsonName('any')] Any: TArray<string>;
  end;

implementation

end.
