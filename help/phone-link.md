# 휴대폰과 주고받기

`TPhoneLink`는 같은 와이파이에 있는 휴대폰에서 사진과 글을 받고 PC의 파일과 글을 휴대폰에 내주는 컴포넌트입니다. 휴대폰에는 아무것도 설치하지 않습니다. PC가 주소 하나를 열고 휴대폰은 카메라로 QR 코드를 읽어 브라우저에서 그 주소를 엽니다. 인터넷을 거치지 않습니다.

`TPhoneLinkView`는 그 주소의 QR 코드와 주소, 연결 상태를 폼에 보여 주는 컨트롤입니다. 둘 다 팔레트의 **Internet**에 있습니다.

## 쓰는 법

1. 폼에 `TPhoneLink`와 `TPhoneLinkView`를 놓고, 뷰의 `Link`에 링크를 연결합니다.
2. 받을 곳을 정합니다. `SaveFolder`에 폴더를 주면 사진이 그 폴더에 저장됩니다. 직접 처리하려면 `OnPhotoReceived`와 `OnTextReceived`를 씁니다.
3. 받기 시작할 때 `Start`, 끝낼 때 `Stop`을 부릅니다.

```pascal
procedure TForm1.ReceiveButtonClick(Sender: TObject);
begin
  PhoneLink1.SaveFolder := 'C:\Inbox';
  PhoneLink1.Start;
end;

procedure TForm1.PhoneLink1PhotoReceived(ASender: TObject; const APhoto: TPhonePhoto;
  var AAccept: Boolean; var AReply: string);
begin
  ListBox1.Items.Add(APhoto.FileName);
  AReply := '받았습니다';
end;
```

`Start`를 부르기 전에는 아무것도 열리지 않습니다. 폼 파일에 저장되는 "켜짐" 속성은 없습니다.

## 받기

| 속성·이벤트 | 뜻 | 기본값 |
|---|---|---|
| `Accepts` | 받을 것. `plaPhotos`, `plaText`, `plaBarcodes` | 사진과 글 |
| `SaveFolder` | 사진을 저장할 폴더. 비우면 저장하지 않고 이벤트에만 넘깁니다. | 비어 있음 |
| `PhotoFormats` | 받을 사진 형식. JPEG, PNG, WebP, HEIC, AVIF. 받지 않는 형식이면 휴대폰에 그렇게 알립니다. | 모두 |
| `MaxPhotoSize` | 사진 한 장의 크기 상한(바이트) | 20 MB |
| `MaxPhotos` | 한 번 열어서 받을 사진 수 | 100 |
| `MaxTextSize` | 글 한 건의 크기 상한(UTF-8 바이트) | 256 KB |
| `MaxTexts` | 한 번 열어서 받을 글 수 | 100 |
| `PhotoMaxSide` | 0이 아니면 휴대폰이 긴 변을 이 픽셀 수 이하로 줄여 JPEG으로 보냅니다. | 0 |
| `OnPhotoReceived` | 사진 한 장을 받았을 때 | |
| `OnTextReceived` | 글 한 건을 받았을 때 | |
| `OnConnected` | 휴대폰이 페이지를 열었을 때 | |

이벤트에서 `AAccept`를 `False`로 바꾸면 받지 않은 것으로 하고(저장한 파일은 지웁니다) 휴대폰에 그렇게 알립니다. `AReply`에 쓴 글은 휴대폰 화면에 나옵니다.

`TPhonePhoto`의 `FileName`은 저장한 경로, `Content`는 사진 바이트, `Extension`은 내용으로 판별한 확장자입니다. `SentName`은 휴대폰에서의 파일 이름인데, 화면에 보이는 용도로만 쓰고 경로를 만드는 데 쓰지 마세요.

이벤트는 메인 스레드에서 불립니다. 메시지 루프가 없는 프로그램은 `EventsOnMainThread`를 끄면 서버 스레드에서 한 번에 하나씩 불립니다.

## 휴대폰으로 바코드 찍기

스캐너가 없을 때 휴대폰을 바코드 스캐너로 씁니다. 휴대폰 페이지의 "바코드 찍기"로 사진을 찍으면 PC가 바코드를 읽습니다. 읽은 값과 프로그램의 답은 휴대폰에 바로 나옵니다. 사진은 남기지 않습니다.

1. 폼에 `TPhoneLink`, `TPhoneLinkView`, `TPhoneScanner`를 놓고 뷰와 스캐너의 `Link`에 링크를 연결합니다. 링크의 `Accepts`에 `plaBarcodes`가 더해집니다.
2. 바코드만 받으려면 `Accepts`에서 `plaPhotos`와 `plaText`를 뺍니다.
3. `Start`를 부릅니다.

```pascal
procedure TForm1.PhoneScanner1Scan(ASender: TObject; const AScan: TBarcodeScan;
  var AAccept: Boolean; var AReply: string);
begin
  AAccept := FindProduct(AScan.Text);
  AReply := if AAccept then ProductName + ', 재고 ' + IntToStr(Stock) else '없는 상품입니다.';
end;
```

`OnScan`은 [바코드 스캐너](barcode-scanning.md)의 `TBarcodeScanner`와 같아서 한 처리기를 함께 써도 됩니다. 폼마다 `TPhoneScanner`를 놓고 같은 `Link`를 주면 앞에 있는 폼이 받습니다. 받을 폼이 없으면 휴대폰에 그렇게 알립니다.

- 사진 한 장에 바코드가 여러 개면 휴대폰에 버튼으로 보여 주고 고르게 합니다. 프로그램에는 고른 것만 옵니다.
- 읽히지 않는 바코드는 번호를 직접 칩니다. 이때 `AScan.Kind`는 `bkUnknown`입니다.
- 여러 대가 함께 찍어도 됩니다. 휴대폰 페이지에 적은 이름이 `AScan.Device`로 옵니다. 이름은 찍은 사람이 적은 것이라 본인 확인에는 쓸 수 없습니다.
- 와이파이가 끊겨 같은 것을 다시 보내도 한 번만 셉니다. 새로 찍으면 새로 셉니다.
- 링크는 30분 뒤에 닫힙니다. 재고 조사처럼 오래 걸리는 일에는 `SessionMinutes`를 늘리세요.
- 읽을 종류는 `BarcodeKinds`로 정합니다. 화면이 없는 프로그램은 `TPhoneScanner` 대신 링크의 `OnBarcode`를 씁니다.

카메라를 비추기만 해도 읽는 기능은 없습니다. 휴대폰 브라우저는 HTTPS가 아닌 페이지에 실시간 카메라를 열어 주지 않습니다.

와이파이가 없거나 손님용 와이파이처럼 기기끼리 통신을 막은 곳에서는 윈도우 설정의 "모바일 핫스팟"을 켜고 휴대폰을 그 와이파이에 연결합니다. 그다음 `Host`에 핫스팟의 주소(보통 `192.168.137.1`)를 적습니다.

주고받는 내용은 암호화되지 않습니다. `AReply`에 고객 이름이나 전화번호 같은 개인정보를 넣지 마세요.

## 내주기

```pascal
PhoneLink1.OfferFile('C:\Reports\2026-12.pdf', '12월 보고서.pdf');
PhoneLink1.OfferText('계좌 123-45-67890', '입금 계좌');
```

내준 것은 휴대폰 페이지의 목록에 나타납니다. `RemoveOffer`와 `ClearOffers`로 거둡니다. 이렇게 내준 것 말고는 휴대폰이 PC에서 읽을 수 있는 것이 없습니다.

## 주소와 포트

- `Host`는 열 PC 주소입니다. 비우면 `PhoneLinkAddresses`의 첫 주소(와이파이, 유선, 가상 어댑터 순)를 씁니다. PC에 주소가 여럿이면 `PhoneLinkAddresses`로 목록을 얻어 사용자가 고르게 하세요.
- `Port`가 0이면 48210~48229 가운데 빈 포트를 씁니다. 지난번에 쓴 포트(`PreferredPort`)를 먼저 시도하므로 다시 열어도 포트가 유지됩니다. 프로그램을 다시 실행해도 유지하려면 `ActivePort`를 저장했다가 `PreferredPort`에 넣습니다.
- `Url`은 휴대폰이 열 주소입니다. 끝부분은 `Start` 때마다 새로 만드는 토큰입니다. 같은 주소를 계속 쓰려면 `KeepToken`을 켜고 `Token`을 저장해 두었다가 넣습니다.
- 처음 열 때 윈도우 방화벽이 허용할지 물을 수 있습니다. "개인 네트워크"에 허용해야 휴대폰이 들어옵니다.

## 보안

같은 네트워크에 있는 누구나 이 주소에 접속을 시도할 수 있습니다. 그래서 다음과 같이 막아 둡니다.

- 주소의 토큰(128비트 난수)이 맞지 않으면 페이지도 주지 않고 아무것도 받지 않습니다. 토큰 없이 보낸 큰 업로드는 본문을 받기 전에 거절합니다.
- 모든 주소(0.0.0.0)로는 열지 않고 고른 주소 하나에만 엽니다. `LocalNetworkOnly`가 켜져 있으면 사설 네트워크 주소에서 온 접속만 받습니다.
- 크기와 개수에 상한이 있고, 사진은 이름이 아니라 내용으로 형식을 판별합니다.
- 저장 파일 이름은 PC가 만듭니다(`phone-날짜-시각-난수.jpg`). 휴대폰이 보낸 이름은 경로에 쓰지 않습니다.
- `SessionMinutes`(기본 30분)가 지나면 저절로 닫힙니다. 0이면 `Stop`까지 열려 있습니다.

남는 한계도 있습니다.

- 암호화하지 않은 HTTP입니다. 같은 네트워크에서 통신을 엿볼 수 있는 사람은 주소의 토큰과 주고받는 내용을 볼 수 있습니다. 공용 와이파이에서는 쓰지 마세요.
- 토큰을 아는 사람은 누구나 보낼 수 있습니다. QR 코드가 보이는 화면을 공유하거나 사진으로 남기지 마세요.
- 받은 사진이 안전한 파일인지는 검사하지 않습니다. 형식만 확인합니다.

## 뷰

`TPhoneLinkView`는 보여 주기만 합니다. `ShowAddress`를 끄면 주소 글자를, `ShowStatus`를 끄면 상태 줄을 숨깁니다. QR 코드는 테마와 관계없이 흰 바탕에 검게 그립니다.

## 패키지

| 패키지 | 유닛 |
|---|---|
| `phonelink` | `Net.PhoneLink`(`TPhoneLink`). 화면이 없습니다. |
| `vclphonelink` | `Vcl.PhoneLinkView`(`TPhoneLinkView`), `Vcl.PhoneScanner`(`TPhoneScanner`) |

앱은 유닛을 `uses`에 적기만 하면 됩니다. 앱을 자기 패키지로 나누어 `requires`를 직접 적는다면, `Net.PhoneLink`를 쓰는 패키지에 `phonelink`를 적습니다. 예전에는 `netserver`에 들어 있었으므로 `netserver`만 적은 패키지는 `LUMI0087` 오류가 납니다. `phonelink`를 더하면 되고, HTTP 서버를 따로 쓰지 않으면 `netserver`는 빼도 됩니다.
