unit Vcl.Image.Bridge;

interface

uses
  System.Classes,
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Vcl.Graphics,

  Vcl.Image,
  Vcl.Image.Types;

type
  /// <summary>Converter that moves images between IImage and VCL's TBitmap by pixel copy.</summary>
  TImageBitmapBridge = class
  public
    /// IImage → TBitmap (converts to BGRA8 or BGR8, then ScanLine copy)
    class procedure CopyToBitmap(const ASource: IImage; ABitmap: TBitmap); static;

    /// Creates a new TBitmap and returns it (owned by the caller)
    class function ToBitmap(const ASource: IImage): TBitmap; static;
  end;

implementation

class procedure TImageBitmapBridge.CopyToBitmap(const ASource: IImage; ABitmap: TBitmap);
var
  LInfo: TLockInfo;
  LSrcRow, LDstRow: PByte;
  LBytesPerPixel: Integer;
begin
  if (ASource = nil) or ASource.IsEmpty or (ABitmap = nil) then
  begin
    Exit;
  end;


  // BGRA8로 통일
  ASource.ConvertTo(pfBGRA8);
  ABitmap.PixelFormat := pf32bit;
  ABitmap.AlphaFormat := afDefined;
  ABitmap.SetSize(ASource.Width, ASource.Height);

  LInfo := ASource.Lock;
  try
    LBytesPerPixel := 4;

    { 주의: 폭·Stride 는 부호 없는 타입이고 루프 변수는 Integer 라, 섞어 곱하면 컴파일러가
      양쪽을 넓히며 W1024 를 낸다. 포인터 산술이니 NativeInt 로 통일한다. }
    for var I := 0 to LInfo.Height - 1 do
    begin
      LSrcRow := LInfo.Pixels;
      Inc(LSrcRow, NativeInt(I) * NativeInt(LInfo.Stride));
      LDstRow := ABitmap.ScanLine[I];
      Move(LSrcRow^, LDstRow^, NativeInt(LInfo.Width) * NativeInt(LBytesPerPixel));
    end;
  finally
    ASource.Unlock;
  end;
end;

class function TImageBitmapBridge.ToBitmap(const ASource: IImage): TBitmap;
begin
  Result := TBitmap.Create;
  try
    CopyToBitmap(ASource, Result);
  except
    Result.Free;
    raise;
  end;
end;

end.
