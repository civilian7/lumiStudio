# 바코드 스캐너

`TBarcodeScanner`를 폼에 놓으면 포커스가 어디 있든 찍은 값이 `OnScan`으로 옵니다. 찍은 글자는 입력 칸에 들어가지 않고 스캐너가 끝에 보내는 Enter가 기본 버튼을 누르지도 않습니다. 팔레트의 **Additional**에 있습니다.

```pascal
procedure TForm1.BarcodeScanner1Scan(ASender: TObject; const AScan: TBarcodeScan;
  var AAccept: Boolean; var AReply: string);
begin
  AAccept := AddProduct(AScan.Text);   // False면 거절하는 소리가 납니다
end;
```

`AScan`에는 글(`Text`), 바코드 종류(`Kind`, 스캐너가 알려 줄 때만), 어느 스캐너인지(`Device`)가 들어 있습니다.

## 연결 방식 고르기

스캐너는 같은 물건이라도 설정에 따라 여러 방식으로 연결됩니다. 어느 방식이든 `OnScan`으로 오고, `AScan.Source`가 방식을 알려 줍니다.

| 스캐너 설명서의 이름 | 지원 | 쓰는 법 |
|---|---|---|
| USB HID Keyboard, Keyboard Wedge, USB-KBD, HID-KBW, 블루투스 HID | 됨 | 그대로 됩니다. [스캐너 등록](#스캐너-등록)을 권합니다. |
| USB COM, USB CDC, USB Serial, Virtual COM, RS-232, 블루투스 SPP | 됨 | `Port`에 `COM3` 같은 이름을 적습니다. |
| USB HID POS | 됨 | `Connections`에 `bssPointOfService`를 더합니다. |
| 윈도우용 드라이버(Point of Service)가 있는 스캐너 | 됨 | `bssPointOfService`를 더합니다. |
| TCP/IP, Ethernet(고정식 스캐너) | 됨 | `NetworkAddress`에 `192.168.0.50:2005`처럼 적습니다. |
| OPOS, JavaPOS, IBM Hand-held, IBM Table-top, USB-OEM, SurePOS | 안 됨 | 제조사 드라이버가 있어야 하는 방식입니다. 위의 방식으로 바꿉니다. |
| SNAPI, SSI, 그 밖의 제조사 전용 방식 | 안 됨 | 제조사 SDK가 있어야 합니다. 위의 방식으로 바꿉니다. |

방식은 스캐너 설명서의 "USB Device Type"이나 "Interface" 장에 있는 설정 바코드를 찍어 바꿉니다. 바꾼 뒤에는 케이블을 뺐다 꽂습니다.

- 처음이라면 키보드 방식으로 시작해 스캐너를 등록하세요. 설정 바코드를 찍을 일이 없습니다.
- QR 코드의 한글이나 GS1 구분 문자를 정확히 받아야 하거나, 빨리 이어 찍는 일이 많다면 직렬 포트나 HID POS가 낫습니다. 키 입력을 거치지 않아 자판, 한글 입력, 포커스의 영향을 받지 않습니다.
- 바코드 종류(`Kind`)까지 필요하면 HID POS로 바꾸거나 스캐너가 AIM 식별자를 붙이게 하고 `ReadAim`을 켭니다.
- 스캐너가 없으면 [휴대폰으로 찍습니다](phone-link.md#휴대폰으로-바코드-찍기). 같은 `OnScan`으로 옵니다.
- 원격 데스크톱에서는 키보드 방식에 `Prefix`를 쓰거나, 원격 연결 설정에서 COM 포트를 넘기고 직렬 포트로 받습니다.

`TBarcodeScanner.Devices`는 지금 연결된 키보드, 직렬 포트, HID POS 스캐너를 돌려줍니다. 설정 화면에서 고르게 할 때 씁니다. `AScan.Device`로 여러 대를 구별합니다.

### 직렬 포트

```pascal
BarcodeScanner1.BaudRate := 9600;    // USB의 가상 포트는 이 값을 보지 않습니다
BarcodeScanner1.Port := 'COM3';
```

포트 이름은 장치 관리자의 "포트(COM & LPT)"에 있습니다. 바코드 하나의 끝은 Enter(CR), 줄 바꿈(LF), ETX로 알고, 아무것도 붙이지 않는 스캐너라면 0.25초 동안 조용할 때 끝난 것으로 봅니다. 한글은 UTF-8과 EUC-KR(CP949)을 모두 읽습니다. 여러 폼에서 같은 포트를 적어도 됩니다.

### HID POS

윈도우가 스캐너로 알아보는 방식입니다. 꽂힌 스캐너를 스스로 찾고 여러 대도 함께 받습니다. 장치 관리자에 "POS HID Barcode scanner"로 나옵니다. 한 번에 한 프로그램만 쓸 수 있어서 기본으로 꺼 두었습니다. 이 프로그램이 앞에 있을 때 가져오고, 뒤에 있을 때 다른 프로그램이 달라고 하면 내어 줍니다.

### 네트워크

스캐너가 서버면 `NetworkAddress`에 스캐너의 주소와 포트를 적습니다. 스캐너가 PC로 접속하는 설정이면 `NetworkListens`를 켜고 `NetworkAddress`에 `:5000`처럼 받을 포트만 적습니다. 이때 윈도우가 방화벽을 물을 수 있고, 그 포트에 닿는 누구나 값을 보낼 수 있으므로 믿을 수 있는 네트워크에서만 쓰세요. 고정식 스캐너는 TCP/IP 출력이 꺼져 나오는 것이 많으니 제조사 설정 프로그램에서 켭니다.

### 끊겼을 때

케이블이 빠지거나 스캐너가 꺼지면 다시 나타날 때까지 기다렸다가 스스로 잇습니다. 화면에 보여 주려면 `OnConnectionChange`를 씁니다.

```pascal
procedure TForm1.BarcodeScanner1ConnectionChange(ASender: TObject; AConnection: TBarcodeScanSource);
begin
  if BarcodeScanner1.ConnectionState(AConnection) = ccsReady then
    StatusLabel.Caption := ''
  else
    StatusLabel.Caption := BarcodeScanner1.ConnectionStateText(AConnection);
end;
```

키보드 방식은 이 이벤트로 알리지 않습니다. 등록한 스캐너가 꽂혀 있는지는 `ConnectionState(bssKeyboard)`로 묻습니다.

## 키보드 방식

USB로 꽂거나 블루투스로 연결하면 바로 글자가 쳐지는 스캐너는 윈도우에 키보드로 보입니다. 사람이 친 것과 가르는 방법은 세 가지이고 위에 적은 것일수록 확실합니다.

| 방법 | 할 일 | 한계 |
|---|---|---|
| 스캐너 등록 | 프로그램에서 `Learn`을 부르고 한 번 찍습니다. | 원격 데스크톱에서는 키보드가 모두 하나로 보여 쓸 수 없습니다. |
| 앞 글자(`Prefix`) | 스캐너가 맨 앞에 정한 글자를 보내게 설정합니다. | 스캐너 설명서의 설정 바코드를 찍어야 합니다. |
| 속도(`GuessBySpeed`) | 없습니다. | 어림이라 기본으로 꺼 두었습니다. 한글 입력 중에는 찍은 글자가 칸에도 남습니다. |

### 스캐너 등록

한 번 찍으면 어느 장치인지, 얼마나 빨리 보내는지, 앞뒤에 무엇을 붙이는지 알아냅니다. 찍은 내용은 남기지 않습니다. 스캐너는 PC마다 다르므로 결과를 폼이 아니라 프로그램 설정에 저장하고, 시작할 때 다시 씁니다.

```pascal
procedure TForm1.RegisterButtonClick(ASender: TObject);
begin
  StatusLabel.Caption := '스캐너로 아무 바코드나 찍으세요.';
  TBarcodeScanner.Learn(
    procedure(AFound: TScannerKeys)
    begin
      if not AFound.Found then
        Exit;                              // 30초가 지났거나 Esc를 눌렀습니다
      BarcodeScanner1.UseKeys(AFound);
      SaveSetting('Scanner', AFound.AsText);
    end);
end;

procedure TForm1.FormCreate(ASender: TObject);
begin
  BarcodeScanner1.UseKeys(TScannerKeys.FromText(LoadSetting('Scanner')));
end;
```

등록한 스캐너는 한글 입력 상태, Caps Lock, 보내는 속도와 관계없이 바코드에 적힌 대로 읽습니다. 그 대신 그 스캐너의 글자는 이 프로그램의 어떤 칸에도 쳐지지 않습니다. 받을 컴포넌트가 없는 화면에서 찍으면 소리만 나고 버립니다. 메시지 상자가 떠 있을 때 찍어도 물음에 답한 것이 되지 않습니다.

기다리는 동안 친 키는 프로그램에 들어가지 않습니다. 사람보다 빠르지 않은 스캐너이거나 `~`처럼 보통 글자를 앞에 붙이는 스캐너라면, 화면에 바코드를 하나 띄우고 그 내용을 `Learn`의 두 번째 인자로 넘기세요. 그 글 앞뒤에 붙은 것이 앞 글자와 뒤 글자입니다.

같은 모델의 키보드가 둘이 아니면 등록은 모델 단위입니다. USB 자리를 옮기거나 같은 모델로 바꿔도 다시 등록하지 않아도 됩니다. 등록을 지우려면 `TBarcodeScanner.KeyboardDevices`를 비웁니다.

### 앞 글자

원격 데스크톱처럼 장치를 가를 수 없는 곳에서 씁니다. 사람이 칠 일이 없는 Ctrl+B(`#2`, STX)를 권합니다. `~`처럼 사람이 치는 글자로 정하면, 그 글자를 칠 때 `KeyInterval`(기본 50밀리초)만큼 늦게 나타납니다. 한글 입력 상태에서 앞 글자를 치고 50밀리초 안에 이어 친 한글은 영문으로 나올 수 있습니다.

앞 글자 다음의 키가 `KeyInterval`보다 늦게 오면 사람이 친 것으로 봅니다. 느린 무선 스캐너라면 값을 늘립니다. 등록한 스캐너는 이 값을 보지 않습니다.

### 글자가 다르게 나올 때

| 보이는 것 | 고칠 것 |
|---|---|
| 한글이 섞여 나옵니다. | 스캐너를 등록하거나 앞 글자를 정합니다. |
| 대문자와 소문자가 바뀝니다. | 스캐너가 Caps Lock을 스스로 맞추는 것입니다. `IgnoreCapsLock`을 끕니다. |
| 기호나 Y, Z가 바뀝니다. | 윈도우의 자판과 스캐너가 흉내 내는 자판이 다릅니다. 스캐너가 미국 자판이면 `Layout`을 `slAmerican`으로 둡니다. |
| QR 코드의 한글이 빠지거나 깨집니다. | 키보드에는 한글 글자 키가 없어서 스캐너마다 보내는 방법이 다릅니다. Alt와 숫자로 보내는 스캐너는 등록하면 읽습니다. 아예 보내지 않는 스캐너라면 키보드가 아닌 방식으로 바꿉니다. |
| 끝이 잘립니다. | 코드 안에 Tab이 든 것입니다. `EndKeys`에서 `bekTab`을 뺍니다. |

GS1 코드의 구분 문자(GS)를 Ctrl+]로 보내는 스캐너라면 글 안에 `#29`로 들어 있습니다. 구분 문자를 보내지 않는 스캐너는 설명서에서 "FNC1"이나 "GS" 설정을 찾아 켭니다.

### 사람이 친 것은 남기지 않습니다

이 프로그램의 창으로 온 키만 보고 다른 프로그램이 앞에 있을 때는 아무것도 보지 않습니다. 앞 글자나 속도로 가르는 동안 잠깐 잡아 둔 키는 스캔이 아니면 순서대로 돌려주고 바로 지웁니다. 파일이나 로그에 적지 않습니다. 암호 칸에서는 앞 글자와 속도를 보지 않고 모든 키를 그대로 보냅니다. 등록한 스캐너만 암호 칸에서도 `OnScan`으로 옵니다.

## 여러 화면

폼마다 하나씩 놓으면 앞에 있는 폼의 것이 받습니다. 데이터 모듈에 놓은 것은 앞에 있는 폼에 받을 것이 없을 때 받습니다.
