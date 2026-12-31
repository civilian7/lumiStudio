unit Vcl.Image.Bridge.Registrar;

(*
  Automatic TPicture.RegisterFileFormat registration
  Just adding it to the uses clause makes TImage.Picture.LoadFromFile use Vcl.Image decoding
*)

interface

implementation

uses
  System.Classes,
  Vcl.Graphics,
  Vcl.Image.Bridge.Graphic;

procedure RegisterAll;
begin
  // 표준 포맷
  TPicture.RegisterFileFormat('jpg',  'JPEG Image (Vcl.Image)',  TImageGraphic);
  TPicture.RegisterFileFormat('jpeg', 'JPEG Image (Vcl.Image)',  TImageGraphic);
  TPicture.RegisterFileFormat('png',  'PNG Image (Vcl.Image)',   TImageGraphic);
  TPicture.RegisterFileFormat('tga',  'TGA Image (Vcl.Image)',   TImageGraphic);
  TPicture.RegisterFileFormat('gif',  'GIF Image (Vcl.Image)',   TImageGraphic);

  // v0.8+ 추가 포맷
  TPicture.RegisterFileFormat('webp', 'WebP Image',            TImageGraphic);
  TPicture.RegisterFileFormat('tif',  'TIFF Image',            TImageGraphic);
  TPicture.RegisterFileFormat('tiff', 'TIFF Image',            TImageGraphic);
  TPicture.RegisterFileFormat('avif', 'AVIF Image',            TImageGraphic);

  { 주의: <b>'bmp' 는 등록하지 않는다</b> — VCL 의 기본이 <c>TBitmap</c> 이라 <c>Picture.LoadFromFile</c> 뒤
    <c>Picture.Bitmap.Canvas</c> 로 그리는 흔한 코드가 있다. 여기서 가져가면 <c>Picture.Bitmap</c> 이 형식을 바꾸며
    그림을 버리고 빈 비트맵을 돌려준다(이 유닛을 링크한 것만으로 그림이 사라진다). }

  { 주의: <b>'svg' 를 여기서 등록하지 않는다.</b> <c>Vcl.Svg</c>(FBControls)이 같은
    확장자를 등록해 <b>둘이 겹쳐 있었다</b> — VCL 의 <c>FindExt</c> 는 뒤에서부터 찾으므로
    <u>나중에 초기화된 쪽이 이긴다</u>. FBControls 가 FBGraphics 를 requires 하니 지금은
    <c>TSvgGraphic</c> 이 이기고 있지만, 그것은 <b>패키지 의존 순서가 우연히 그런 것</b>이지
    누가 정한 것이 아니었다 — uses 차례가 달라지는 앱에서는 뒤집힐 수 있었다.
    SVG 는 전용 렌더러(Direct2D SVG)를 가진 <c>TSvgGraphic</c> 이 맡는 것이 맞으므로,
    <b>지금 동작을 그대로 두되 그것을 명시로</b> 바꾼다. }

  System.Classes.RegisterClass(TImageGraphic);
end;

procedure UnregisterAll;
begin
  TPicture.UnregisterGraphicClass(TImageGraphic);
  System.Classes.UnRegisterClass(TImageGraphic);
end;

initialization
  RegisterAll;

finalization
  UnregisterAll;

end.
