# Scheduled tasks and system monitors

How to register the application's tasks with the Task Scheduler and how to watch the network, devices, processes and performance counters. All of it is in `rtlwinx`, for Windows only. Folders, services and the event log are in the [platform reference](../platform-reference.md), "System information and monitors".

## Scheduled tasks

`TScheduledTasks` (`System.ScheduledTasks`) registers what Windows runs even when the application is closed.

```pascal
var Task := TScheduledTask.Create('Nightly backup', 'C:\Program Files\MyApp\backup.exe', '--all');
Task.Description := 'Backs up the data every night';
Task.AddTrigger(TTaskTrigger.Daily(EncodeTime(2, 0, 0, 0)));
TScheduledTasks.Save(Task);                                  // replaces the one of the same name

var Outcome := TScheduledTasks.Run('Nightly backup', 60000); // runs it now, waits up to a minute
if Outcome.Outcome <> roSucceeded then
  ShowMessage(Outcome.Text);

for var Item in TScheduledTasks.List do                      // this application's tasks
  Memo1.Lines.Add(Item.Task.Name + ': ' + Item.LastResult.Text);

TScheduledTasks.Delete('Nightly backup');
```

The program and its arguments are separate. A path with spaces needs no quotes; an argument with spaces goes through `QuoteArg` (`System.Process`).

Only tasks under the application's folder, `TScheduledTasks.Folder` (by default `\Company\App`), are created, changed, run and deleted. The others can be read: `List('\', True)`.

| Trigger | How |
|---|---|
| once | `Once(Time)` |
| every day, every few days | `Daily(Time, Days)` |
| on weekdays | `Weekly(Time, [twMonday, twFriday])` |
| on days of the month, on its last day | `Monthly(Time, [1, 15])`, `MonthEnd(Time)` |
| on a weekday of the month | `MonthlyWeekday(Time, [tnSecond], [twTuesday])` |
| every few minutes | `Interval(TTimeSpan.FromMinutes(30))` |
| at logon | `Logon`; of any user, `AnyLogon` |
| when the computer starts | `Startup` |
| on an event log record | `OnEvent(Query)` |

### Defaults that differ from Windows

A task made in the Task Scheduler does not start on battery, is stopped after three days, runs at a low priority and skips what it missed while the PC was off. The defaults of `TScheduledTask` are the other way round: it runs on battery, without a time limit, at normal priority, and a missed run is made up for once when the PC is on. Change them with `StartOnBattery`, `KeepOnBattery`, `TimeLimit`, `Priority` and `RunMissed`.

### What needs an administrator

Only an administrator can register a task with any of these. Without the permission the exception says which of them it was.

- running when the computer starts, when another user logs on, or on an event of the `Security` log
- the highest privileges (`Highest`)
- running without a logon (`tlWithoutPassword`), a service account (`tlService`), another user

A task with `tlWithoutPassword` cannot use network shares. To back up to a share use `tlPassword` and pass the password to `Save`. Windows keeps the password; lumi stores it nowhere.

### Results

`LastResult.Outcome` of `roNotRun` means that the task has not run yet, which is not a failure. `roExitCode` is a program that ended with an exit code other than 0, `roNotStarted` one that could not start, such as a missing file.

## Network

`TNetworkMonitor` calls `OnChange` when the network is lost or back and when the addresses of this PC change.

```pascal
procedure TMainForm.NetworkMonitor1Change(Sender: TObject; const AChange: TNetworkChange);
begin
  OfflineLabel.Visible := not AChange.State.HasNetwork;
  if AChange.Restored then
    SendPendingRows;
end;
```

The state at the start is no event: read `TNetworkMonitor.Current`. `State.Metered` is `True` on a connection with a data limit.

A network does not mean that the server can be reached. Keep handling requests that fail, and use this event to choose when to try again. On a company network without internet access `Connectivity` is `ncLocal` although the server answers.

## Devices

`TDeviceMonitor` calls `OnConnect` and `OnDisconnect` when a USB device, a serial port or a drive is plugged in or out.

```pascal
DeviceMonitor1.Kinds := [dkSerialPort];

procedure TMainForm.DeviceMonitor1Connect(Sender: TObject; const ADevice: TMonitoredDevice);
begin
  if (ADevice.VendorId = $0403) and (ADevice.ProductId = $6001) then
    OpenScale(ADevice.PortName);     // 'COM3'
end;
```

`TDeviceMonitor.Devices` lists what is plugged in now. One thing can come as several devices: a USB serial adapter comes once as a USB device and once as a serial port. Leave in `Kinds` only what you use; `ContainerId` is the same for the devices of one thing. Input devices (`dkHid`) are off by default.

A drive is reported once it has its letter; `Paths` holds it, such as `E:\`. Network drives are not reported.

## Processes

`TProcessMonitor` measures processes every `IntervalMs` for `OnSample` and tells their start and end with `OnStart` and `OnExit`.

```pascal
ProcessMonitor1.Names := 'OrderServer.exe';

procedure TMainForm.ProcessMonitor1Exit(Sender: TObject; const AProcess: TProcessExit);
begin
  if AProcess.CodeKnown and (AProcess.ExitCode <> 0) then
    ShowWarning(Format('%s: %d', [AProcess.Process.Name, AProcess.ExitCode]));
end;
```

`CpuPercent` is the share of the whole PC, as in Task Manager. For leaks look at `PrivateBytes` and `HandleCount`. When `AccessError` is not 0 the values could not be read for want of permission, and a 0 there is no value.

A process that starts and ends between two measurements is not reported. To measure without the component use `TProcessSampler`.

## Performance counters

`TPerfCounters` measures performance counters of Windows every `IntervalMs`. Their names are the English ones in every language of Windows.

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

`(*)` is every instance. `TPerfCounters.Measure([...])` measures once; percentages and amounts per second need two measurements, so it waits a second by default.

A counter that does not exist raises an exception. When the counter exists but its instance does not at the moment (a program that is not running) `Known` is `False` and `ErrorText` says why.

## Diagnostics and WMI

```pascal
for var Row in TWmi.Query('SELECT Name, DriverVersion FROM Win32_VideoController') do
  Memo1.Lines.Add(Row.Text('Name') + ' ' + Row.Text('DriverVersion'));

Memo1.Text := TSysInfo.ToJson;
```

`TSysInfo.ToJson` (`System.SysInfo`) writes what this computer is and how it is doing as JSON, to attach to a support request. Serial numbers, the names of the user and the computer, IP and MAC addresses and the names given to printers, volumes, network connections and devices are left out by default; `omitted` lists what was. The installed programs are in it, so show it to the user before sending it. `TSysInfo.ToJson([sipOS, sipMemory])` writes only those parts.

`TWmi.Query` (`System.Wmi`) reads through WMI the rare things `TSysInfo` does not have. WMI is slow and may not answer, so there is a time limit (15 seconds by default) and `EWmi` is raised beyond it. Call it on a worker thread in an app with windows. Use `TWmi.Quote` for text in a condition. Do not query `Win32_Product`: the query alone checks and even repairs the installed programs. Use `TSysInfo.InstalledPrograms`.

## Security status and updates

All of these only read. They need no administrator, and what cannot be read raises an exception instead of giving an empty list.

```pascal
if TSecurityStatus.Health(saAntivirus) = shPoor then
  Memo1.Lines.Add('Check the antivirus.');
if TSecurityStatus.BitLocker('C:') = blOff then
  Memo1.Lines.Add('Drive C: is not encrypted.');
for var Rule in TFirewall.RulesForPort(8080) do
  Memo1.Lines.Add(Rule.Name);
for var Item in TStartupPrograms.List do
  Memo1.Lines.Add(Item.Name + ' ' + Item.FileName);
if TWindowsUpdates.RestartRequired then
  Memo1.Lines.Add('Windows needs a restart.');
```

- `TSecurityStatus` (`System.SecurityStatus`) reads what the Windows Security Center knows of antivirus, firewall and automatic updates, the products registered there, the TPM and BitLocker. What is not known is unknown (`shUnknown`, `sqUnknown`, `blUnknown`), not off. Windows Server has no Security Center: `Health` is always unknown and `Products` raises an exception.
- `TFirewall` (`System.Firewall`) reads the settings of each kind of network and the rules. Even with an allowing rule, a blocking one, another vendor's firewall or a router may stop the connection.
- `TStartupPrograms` (`System.Startup`) reads the `Run` keys of the registry and the startup folders. What starts by a scheduled task, as a service or as a Store app is not listed.
- `TWindowsUpdates` (`System.WindowsUpdates`) reads whether a restart is needed, the history and the pending updates. Finding those may take minutes: use `SearchAsync` in an app with windows and call `Cancel` when the window closes. Nothing is downloaded or installed.

This is information for support, not proof of safety. An administrator of the computer can make it look different, so do not allow or refuse access by it.

## Wi-Fi, shares, Bluetooth, USB and sound

```pascal
for var Item in TShares.List do
  Memo1.Lines.Add(Item.Name);
for var Device in TBluetooth.Devices do
  Memo1.Lines.Add(Device.Name);
for var Device in TSysInfo.UsbDevices do
  Memo1.Lines.Add(StringOfChar(' ', Device.Level * 2) + Device.Name);
```

- `TWifi` (`System.Wifi`) reads the adapters, the current connection and the networks in sight. From Windows 11 24H2 `Connection` and `Networks` need the permission for the location, and Windows may ask the user at the first call: call them when the user can tell why, such as at a click. Saved passwords are not read.
- `TShares.List` (`System.Shares`) works for everyone. Depending on Windows the folder paths and the number of connections may be given to an administrator only: see `DetailsKnown`. The connected users (`Sessions`) and the open files (`OpenFiles`) need an administrator and raise an exception otherwise.
- `TBluetooth` (`System.Bluetooth`) reads the radios and the paired devices. Devices that are Low Energy only are not listed.
- `TSysInfo.UsbDevices` gives the hubs and devices as they are plugged in, `TSysInfo.AudioDevices` the speakers and microphones, those turned off included.

## The thread of the events

The monitors' events come on the main thread. A console program or a service without a message loop sets `EventThread := etWorker`. After `Active := False` or `Free` returns no event comes; both may be called inside an event. Turning a monitor on raises an exception when it fails; what goes wrong later comes as `OnError`.
