unit Winapi.UI.Notifications;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ The part of Delphi's Winapi.UI.Notifications that the platform uses: toast notifications, each interface declared up to the last method the platform
  calls (the vtable order is that of Windows). }

interface

{ enumerations of Windows: 4 bytes, as it writes them into "out" parameters }
{$MINENUMSIZE 4}

uses
  Winapi.WinRT, Winapi.DataRT;

type
  { whether a toast that is sent is shown (Windows' order) }
  {$SCOPEDENUMS ON}
  NotificationSetting = (Enabled = 0, DisabledForApplication = 1, DisabledForUser = 2,
    DisabledByGroupPolicy = 3, DisabledByManifest = 4);
  {$SCOPEDENUMS OFF}

  IToastNotification = interface(IInspectable)
    ['{997E2675-059E-4E60-8B06-1760917C8B80}']
  end;

  IToastNotificationFactory = interface(IInspectable)
    ['{04124B20-82C6-4229-B109-FD9ED4662B53}']
    function CreateToastNotification(content: Xml_Dom_IXmlDocument): IToastNotification; safecall;
  end;

  IToastNotifier = interface(IInspectable)
    ['{75927B93-03F3-41EC-91D3-6E5BAC1B38E7}']
    procedure Show(notification: IToastNotification); safecall;
    procedure Hide(notification: IToastNotification); safecall;
    function get_Setting: NotificationSetting; safecall;
    property Setting: NotificationSetting read get_Setting;
  end;

  IToastNotificationManagerStatics = interface(IInspectable)
    ['{50AC103F-D235-4598-BBEF-98FE4D1A3AD4}']
    function CreateToastNotifier: IToastNotifier; overload; safecall;
    function CreateToastNotifier(applicationId: HSTRING): IToastNotifier; overload; safecall;
  end;

implementation

end.
