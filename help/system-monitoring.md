# 예약 작업과 시스템 감시

작업 스케줄러에 앱의 작업을 등록하고, 네트워크, 장치, 프로세스, 성능 카운터를 살피는 방법입니다. 모두 `rtlwinx`에 있고 Windows에서만 씁니다. 폴더, 서비스, 이벤트 기록은 [플랫폼 참고서](platform-reference.md)의 "System information and monitors"에 있습니다.

## 예약 작업

`System.ScheduledTasks`의 `TScheduledTasks`는 앱이 꺼져 있어도 Windows가 실행할 작업을 등록합니다.

```pascal
var Task := TScheduledTask.Create('Nightly backup', 'C:\Program Files\MyApp\backup.exe', '--all');
Task.Description := '밤마다 자료를 백업합니다';
Task.AddTrigger(TTaskTrigger.Daily(EncodeTime(2, 0, 0, 0)));
TScheduledTasks.Save(Task);                                  // 같은 이름이 있으면 바꿉니다

var Outcome := TScheduledTasks.Run('Nightly backup', 60000); // 지금 실행하고 1분까지 기다립니다
if Outcome.Outcome <> roSucceeded then
  ShowMessage(Outcome.Text);

for var Item in TScheduledTasks.List do                      // 이 앱의 작업
  Memo1.Lines.Add(Item.Task.Name + ': ' + Item.LastResult.Text);

TScheduledTasks.Delete('Nightly backup');
```

실행 파일과 인자는 따로 적습니다. 경로에 빈칸이 있어도 따옴표를 붙이지 않습니다. 인자 하나에 빈칸이 있으면 `QuoteArg`(`System.Process`)로 감쌉니다.

만들고, 바꾸고, 실행하고, 지우는 것은 앱의 폴더 `TScheduledTasks.Folder`(기본 `\회사\앱`) 아래의 작업만 됩니다. 다른 폴더의 작업은 `List('\', True)`처럼 볼 수만 있습니다.

| 실행 조건 | 만드는 법 |
|---|---|
| 한 번 | `Once(시각)` |
| 매일, 며칠마다 | `Daily(시각, 며칠)` |
| 요일마다 | `Weekly(시각, [twMonday, twFriday])` |
| 달마다 며칠, 말일 | `Monthly(시각, [1, 15])`, `MonthEnd(시각)` |
| 달마다 몇째 요일 | `MonthlyWeekday(시각, [tnSecond], [twTuesday])` |
| 몇 분마다 | `Interval(TTimeSpan.FromMinutes(30))` |
| 로그온할 때 | `Logon`, 모든 사용자는 `AnyLogon` |
| 컴퓨터를 시작할 때 | `Startup` |
| 이벤트 기록이 생겼을 때 | `OnEvent(Query)` |

### Windows와 다른 기본값

작업 스케줄러 창에서 만든 작업은 배터리로 쓸 때 시작하지 않고, 사흘이 지나면 멈추고, 낮은 우선순위로 돌고, PC가 꺼져 있어 놓친 것을 건너뜁니다. `TScheduledTask`의 기본값은 반대입니다. 배터리에서도 돌고, 시간 제한이 없고, 보통 우선순위이고, 놓친 것은 PC가 켜진 뒤에 한 번 실행합니다. `StartOnBattery`, `KeepOnBattery`, `TimeLimit`, `Priority`, `RunMissed`로 바꿉니다.

### 관리자가 필요한 것

다음 가운데 하나라도 든 작업은 관리자만 등록할 수 있습니다. 권한이 없으면 예외의 글에 무엇 때문인지 나옵니다.

- 컴퓨터를 시작할 때나 다른 사용자가 로그온할 때 실행, `Security` 이벤트로 실행
- 가장 높은 권한(`Highest`)
- 로그온하지 않아도 실행(`tlWithoutPassword`), 서비스 계정(`tlService`), 다른 사용자

`tlWithoutPassword`로 도는 작업은 네트워크 공유를 쓰지 못합니다. 공유 폴더에 백업해야 하면 `tlPassword`를 쓰고 `Save`에 암호를 넘깁니다. 암호는 Windows가 보관하고 lumi는 어디에도 남기지 않습니다.

### 결과

`LastResult.Outcome`이 `roNotRun`이면 아직 실행하지 않은 것이고 실패가 아닙니다. `roExitCode`는 프로그램이 0이 아닌 종료 코드로 끝난 것, `roNotStarted`는 파일이 없는 것처럼 시작하지 못한 것입니다.

## 네트워크

`TNetworkMonitor`는 네트워크가 끊기거나 이어질 때, 이 PC의 주소가 바뀔 때 `OnChange`를 부릅니다.

```pascal
procedure TMainForm.NetworkMonitor1Change(Sender: TObject; const AChange: TNetworkChange);
begin
  OfflineLabel.Visible := not AChange.State.HasNetwork;
  if AChange.Restored then
    SendPendingRows;
end;
```

켤 때의 상태는 이벤트로 오지 않습니다. 시작할 때는 `TNetworkMonitor.Current`를 봅니다. 요금제 한도가 있는 연결이면 `State.Metered`가 `True`입니다.

네트워크가 있다고 서버에 닿는 것은 아닙니다. 요청이 실패했을 때의 처리는 그대로 두고, 이 이벤트는 다시 시도할 때를 고르는 데 씁니다. 인터넷이 막힌 사내망에서는 서버에 닿아도 `Connectivity`가 `ncLocal`입니다.

## 장치

`TDeviceMonitor`는 USB 장치, 직렬 포트, 드라이브를 꽂고 뽑을 때 `OnConnect`와 `OnDisconnect`를 부릅니다.

```pascal
DeviceMonitor1.Kinds := [dkSerialPort];

procedure TMainForm.DeviceMonitor1Connect(Sender: TObject; const ADevice: TMonitoredDevice);
begin
  if (ADevice.VendorId = $0403) and (ADevice.ProductId = $6001) then
    OpenScale(ADevice.PortName);     // 'COM3'
end;
```

지금 꽂혀 있는 것은 `TDeviceMonitor.Devices`로 봅니다. 물건 하나가 여러 장치로 올 수 있습니다. USB 직렬 변환기는 USB 장치로 한 번, 직렬 포트로 한 번 옵니다. `Kinds`에 쓸 것만 남기고, 같은 물건인지는 `ContainerId`로 봅니다. 입력 장치(`dkHid`)는 기본으로 빠져 있습니다.

드라이브는 글자가 붙은 뒤에 알리고 `Paths`에 `E:\`처럼 들어 있습니다. 네트워크 드라이브는 오지 않습니다.

## 프로세스

`TProcessMonitor`는 `IntervalMs`마다 프로세스를 재서 `OnSample`로, 시작한 것과 끝난 것을 `OnStart`와 `OnExit`로 알립니다.

```pascal
ProcessMonitor1.Names := 'OrderServer.exe';

procedure TMainForm.ProcessMonitor1Exit(Sender: TObject; const AProcess: TProcessExit);
begin
  if AProcess.CodeKnown and (AProcess.ExitCode <> 0) then
    ShowWarning(Format('%s: %d', [AProcess.Process.Name, AProcess.ExitCode]));
end;
```

`CpuPercent`는 작업 관리자처럼 PC 전체에 대한 몫입니다. 메모리가 새는지는 `PrivateBytes`와 `HandleCount`로 봅니다. `AccessError`가 0이 아니면 권한이 없어 읽지 못한 것이고, 그때의 0은 값이 아닙니다.

간격 사이에 시작했다가 끝난 프로세스는 알리지 않습니다. 화면 없이 한 번씩 재려면 `TProcessSampler`를 직접 씁니다.

## 성능 카운터

`TPerfCounters`는 Windows의 성능 카운터를 `IntervalMs`마다 잽니다. 카운터 이름은 한국어 Windows에서도 영어로 적습니다.

```pascal
PerfCounters1.Counters.Add('\Processor(_Total)\% Processor Time');
PerfCounters1.Counters.Add('\LogicalDisk(*)\% Free Space');

procedure TMainForm.PerfCounters1Sample(Sender: TObject; const ASamples: TArray<TPerfSample>);
begin
  for var Sample in ASamples do
    if Sample.Known then
      Memo1.Lines.Add(Format('%s %s: %.1f', [Sample.Counter, Sample.Instance, Sample.Value]));
end;
```

`(*)`는 있는 것 모두입니다. 한 번만 재려면 `TPerfCounters.Measure([...])`를 씁니다. 백분율과 초마다의 양은 두 번 재야 나오므로 기본으로 1초를 기다립니다.

없는 카운터는 예외입니다. 카운터는 있지만 그 인스턴스가 지금 없으면(꺼진 프로그램) `Known`이 `False`이고 까닭은 `ErrorText`에 있습니다.

## 진단 자료와 WMI

```pascal
for var Row in TWmi.Query('SELECT Name, DriverVersion FROM Win32_VideoController') do
  Memo1.Lines.Add(Row.Text('Name') + ' ' + Row.Text('DriverVersion'));

Memo1.Text := TSysInfo.ToJson;
```

`TSysInfo.ToJson`(`System.SysInfo`)은 이 PC의 사양과 상태를 JSON 글로 만듭니다. 지원을 요청할 때 붙이는 자료로 씁니다. 일련번호, 사용자와 PC의 이름, IP와 MAC 주소, 프린터·볼륨·네트워크 연결·장치에 붙인 이름은 기본으로 빠지고, 뺀 항목은 `omitted`에 적힙니다. 설치된 프로그램의 목록은 들어가므로 보내기 전에 사용자에게 보여 주십시오. 필요한 것만 넣으려면 `TSysInfo.ToJson([sipOS, sipMemory])`처럼 부릅니다.

`TWmi.Query`(`System.Wmi`)는 `TSysInfo`에 없는 드문 정보를 WMI로 읽습니다. 느리고 답이 없을 수도 있어 시간 한도(기본 15초)가 있으며, 넘으면 `EWmi` 예외가 납니다. 화면이 있는 앱에서는 작업 스레드에서 부르십시오. 조건에 글을 넣을 때는 `TWmi.Quote`를 씁니다. `Win32_Product`는 조회만으로 설치된 프로그램을 검사하고 고치기까지 하므로 쓰지 말고 `TSysInfo.InstalledPrograms`를 쓰십시오.

## 보안 상태와 업데이트

모두 읽기만 합니다. 관리자가 아니어도 되고, 읽지 못하면 빈 목록이 아니라 예외가 납니다.

```pascal
if TSecurityStatus.Health(saAntivirus) = shPoor then
  Memo1.Lines.Add('백신을 확인하십시오.');
if TSecurityStatus.BitLocker('C:') = blOff then
  Memo1.Lines.Add('C: 드라이브가 암호화되어 있지 않습니다.');
for var Rule in TFirewall.RulesForPort(8080) do
  Memo1.Lines.Add(Rule.Name);
for var Item in TStartupPrograms.List do
  Memo1.Lines.Add(Item.Name + ' ' + Item.FileName);
if TWindowsUpdates.RestartRequired then
  Memo1.Lines.Add('Windows를 다시 시작해야 합니다.');
```

- `TSecurityStatus`(`System.SecurityStatus`)는 Windows 보안 센터가 보는 백신·방화벽·자동 업데이트의 상태와 등록된 제품, TPM, BitLocker를 읽습니다. 모르는 것은 꺼짐이 아니라 모름(`shUnknown`, `sqUnknown`, `blUnknown`)입니다. Windows Server에는 보안 센터가 없어 `Health`는 늘 모름이고 `Products`는 예외입니다.
- `TFirewall`(`System.Firewall`)은 네트워크 종류마다의 설정과 규칙을 읽습니다. 허용 규칙이 있어도 막는 규칙, 다른 회사의 방화벽, 공유기가 연결을 막을 수 있습니다.
- `TStartupPrograms`(`System.Startup`)는 레지스트리의 `Run` 키와 시작 폴더를 읽습니다. 예약 작업, 서비스, 스토어 앱으로 시작하는 것은 나오지 않습니다.
- `TWindowsUpdates`(`System.WindowsUpdates`)는 다시 시작해야 하는지, 설치 기록, 남은 업데이트를 읽습니다. 남은 업데이트 찾기는 몇 분 걸리기도 하므로 화면이 있는 앱에서는 `SearchAsync`를 쓰고, 창을 닫을 때 `Cancel`을 부르십시오. 내려받거나 설치하지는 않습니다.

이 상태는 지원할 때 참고하는 자료이지 안전하다는 증명이 아닙니다. PC의 관리자는 다르게 보이게 할 수 있으므로, 이것으로 접근을 허용하거나 막지 마십시오.

## Wi-Fi, 공유, 블루투스, USB, 소리

```pascal
for var Item in TShares.List do
  Memo1.Lines.Add(Item.Name);
for var Device in TBluetooth.Devices do
  Memo1.Lines.Add(Device.Name);
for var Device in TSysInfo.UsbDevices do
  Memo1.Lines.Add(StringOfChar(' ', Device.Level * 2) + Device.Name);
```

- `TWifi`(`System.Wifi`)는 어댑터, 지금의 연결, 보이는 네트워크를 읽습니다. Windows 11 24H2부터 `Connection`과 `Networks`에는 위치 권한이 있어야 하고 처음 부를 때 Windows가 사용자에게 물을 수 있으니, 사용자가 단추를 눌렀을 때처럼 까닭을 알 수 있는 때 부르십시오. 저장된 암호는 읽지 않습니다.
- `TShares`(`System.Shares`)의 `List`는 누구나 됩니다. 폴더의 경로와 접속 수는 Windows에 따라 관리자에게만 나올 수 있으니 `DetailsKnown`을 보십시오. 접속한 사용자(`Sessions`)와 열린 파일(`OpenFiles`)은 관리자로 실행해야 하고, 아니면 예외가 납니다.
- `TBluetooth`(`System.Bluetooth`)는 라디오와 짝지은 장치를 읽습니다. 저전력(LE)만 쓰는 장치는 나오지 않습니다.
- `TSysInfo.UsbDevices`는 허브와 장치를 꽂힌 차례대로, `TSysInfo.AudioDevices`는 스피커와 마이크를 꺼 둔 것까지 돌려줍니다.

## 이벤트가 오는 스레드

감시 컴포넌트의 이벤트는 메인 스레드에서 옵니다. 메시지 루프가 없는 콘솔 프로그램과 서비스에서는 `EventThread := etWorker`로 둡니다. `Active := False`나 해제가 끝난 뒤에는 이벤트가 오지 않고, 이벤트 안에서 끄거나 해제해도 됩니다. 켤 때 실패하면 예외가 나고, 켜진 뒤의 문제는 `OnError`로 옵니다.
