/// <summary>The part every package of the application uses: a class, a variable all of them share, a resource.</summary>
unit Shop.Core;

interface

resourcestring
  SShopOpen = 'open';
  SShopClosed = 'closed';

const
  { typed constants that follow a resourcestring, and a WideString one }
  ShopStates: array[0..1] of string = (SShopOpen, SShopClosed);
  ShopWide: WideString = 'wide shop';

type
  TShopCore = class
  end;

var
  ShopVisits: Integer;
  { what the loaded package's constants were as its unit was initialized }
  ShopReportTexts: string;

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
  { of the package AClass is in, which may be another one than this unit's }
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
