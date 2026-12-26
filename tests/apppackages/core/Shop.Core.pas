/// <summary>The part every package of the application uses: a class, a variable all of them share, a resource.</summary>
unit Shop.Core;

interface

type
  TShopCore = class
  end;

var
  ShopVisits: Integer;

{ a text resource (RCDATA) of the package AClass is in }
function ResourceText(AClass: TClass; const AName: string): string;
{ RATES of this package }
function ShopRates: string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes;
{$ENDREGION}

function ResourceText(AClass: TClass; const AName: string): string;
begin
  { the package's own module: HInstance is the program's }
  var Resource := TResourceStream.Create(FindClassHInstance(AClass), AName, RT_RCDATA);
  try
    var Bytes: TBytes;
    SetLength(Bytes, Resource.Size);
    Resource.ReadBuffer(Bytes[0], Length(Bytes));
    Result := TEncoding.UTF8.GetString(Bytes);
  finally
    Resource.Free;
  end;
end;

function ShopRates: string;
begin
  Result := ResourceText(TShopCore, 'RATES');
end;

end.
