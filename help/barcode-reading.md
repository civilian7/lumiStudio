# 바코드 읽기

`TBarcodeReader`는 그림에서 바코드와 QR 코드를 찾아 읽습니다. 사진 파일, 스캔한 문서, 비트맵, 클립보드에 복사한 화면을 읽을 수 있습니다. 팔레트의 **Additional**에 있고, 화면이 없는 프로그램에서는 유닛 `System.Barcode.Reader`만으로 씁니다.

```pascal
uses
  System.Barcode.Reader, Vcl.BarcodeReader;

procedure TForm1.OpenButtonClick(Sender: TObject);
begin
  for var Found in BarcodeReader1.ReadFile('C:\Scans\box.jpg') do
    Memo1.Lines.Add(BarcodeKindName(Found.Kind) + ': ' + Found.Text);
end;
```

| 함수 | 읽는 것 |
|---|---|
| `ReadFile`, `ReadImage` | 그림 파일이나 그 내용(PNG, JPEG, BMP, GIF, TIFF, WebP). 폰 사진은 찍은 방향대로 세워서 봅니다. |
| `ReadGraphic` | 비트맵과 그 밖의 `TGraphic`(`Vcl.BarcodeReader`) |
| `ReadClipboard` | 클립보드의 그림(`Vcl.BarcodeReader`) |
| `ReadGray`, `ReadBgra` | 메모리에 있는 화소 |

결과에는 글(`Text`), 원래 바이트(`Content`), 종류(`Kind`), 네 꼭짓점(`Corners`), 기운 각도(`Angle`)가 들어 있습니다. 막대 바코드의 각도는 20도쯤 틀릴 수 있습니다. 바코드가 없는 그림은 오류가 아니라 빈 결과입니다. 열 수 없는 그림이거나 `lumibarcode.dll`이 없으면 `EBarcodeReaderError`가 까닭을 알려 줍니다.

## 찾는 종류

`Kinds`에 고른 종류만 찾습니다. 기본은 QR Code, Data Matrix, Code 128, Code 39, EAN-13, EAN-8, ITF입니다. UPC-A, UPC-E, Code 93, Codabar, PDF417, Aztec은 쓸 때만 켭니다. 종류를 모두 켜면 느려지고, 글자나 표의 선을 바코드로 잘못 읽기도 합니다.

ITF는 바코드 일부만 보여도 더 짧은 번호로 읽힙니다. 그래서 `ItfMinLength`(기본 14, 상자에 찍는 ITF-14의 길이)보다 짧은 것은 버립니다. 더 짧은 ITF를 쓴다면 그 길이로 낮춥니다.

## 속도와 정확도

- `TryHarder`(기본 켜짐)는 90도로 누운 것, 흐린 것, 흰색과 검은색이 뒤집힌 것까지 찾습니다. 화면에서 복사한 깨끗한 그림만 읽는다면 꺼도 됩니다.
- `FindTilted`(기본 켜짐)는 하나도 못 찾았을 때만 그림을 돌려 다시 찾습니다. 비스듬히 찍은 막대 바코드를 위한 것이고, 바코드가 없는 그림에서는 그만큼 더 걸립니다.
- 스캔한 A4처럼 큰 그림은 작업 스레드에서 읽으세요. 속성을 바꾸지 않는 동안에는 컴포넌트 하나를 여러 스레드가 함께 써도 됩니다.

심하게 흐리거나 빛이 비친 사진은 읽지 못합니다. 읽은 번호는 입력값으로 다루고, 상품이 있는지는 프로그램에서 확인하세요.

한글이 든 QR 코드는 UTF-8과 EUC-KR을 모두 읽습니다.
