unit Winapi.Security.Credentials;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ The part of Delphi's Winapi.Security.Credentials that the platform uses, for
  MoonCompiler (FPC): Windows Hello's UserConsentVerifier. }

interface

{ enumerations of Windows: 4 bytes, as it writes them into "out" parameters }
{$MINENUMSIZE 4}

{$SCOPEDENUMS ON}

uses
  Winapi.WinRT, Winapi.CommonTypes;

type
  UI_UserConsentVerificationResult = (Verified = 0, DeviceNotPresent = 1, NotConfiguredForUser = 2,
    DisabledByPolicy = 3, DeviceBusy = 4, RetriesExhausted = 5, Canceled = 6);
  UI_UserConsentVerifierAvailability = (Available = 0, DeviceNotPresent = 1, NotConfiguredForUser = 2,
    DisabledByPolicy = 3, DeviceBusy = 4);

  IAsyncOperation_1__UI_UserConsentVerifierAvailability = interface;
  IAsyncOperation_1__UI_UserConsentVerificationResult = interface;

  AsyncOperationCompletedHandler_1__UI_UserConsentVerifierAvailability = interface(IUnknown)
    ['{28988174-ACE2-5C15-A0DF-580A26D94294}']
    procedure Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerifierAvailability; asyncStatus: AsyncStatus); safecall;
  end;

  IAsyncOperation_1__UI_UserConsentVerifierAvailability = interface(IInspectable)
    ['{DDD384F3-D818-5D83-AB4B-32119C28587C}']
    procedure put_Completed(handler: AsyncOperationCompletedHandler_1__UI_UserConsentVerifierAvailability); safecall;
    function get_Completed: AsyncOperationCompletedHandler_1__UI_UserConsentVerifierAvailability; safecall;
    function GetResults: UI_UserConsentVerifierAvailability; safecall;
  end;

  AsyncOperationCompletedHandler_1__UI_UserConsentVerificationResult = interface(IUnknown)
    ['{0CFFC6C9-4C2B-5CD4-B38C-7B8DF3FF5AFB}']
    procedure Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerificationResult; asyncStatus: AsyncStatus); safecall;
  end;

  IAsyncOperation_1__UI_UserConsentVerificationResult = interface(IInspectable)
    ['{FD596FFD-2318-558F-9DBE-D21DF43764A5}']
    procedure put_Completed(handler: AsyncOperationCompletedHandler_1__UI_UserConsentVerificationResult); safecall;
    function get_Completed: AsyncOperationCompletedHandler_1__UI_UserConsentVerificationResult; safecall;
    function GetResults: UI_UserConsentVerificationResult; safecall;
  end;

  UI_IUserConsentVerifierStatics = interface(IInspectable)
    ['{AF4F3F91-564C-4DDC-B8B5-973447627C65}']
    function CheckAvailabilityAsync: IAsyncOperation_1__UI_UserConsentVerifierAvailability; safecall;
    function RequestVerificationAsync(message: HSTRING): IAsyncOperation_1__UI_UserConsentVerificationResult; safecall;
  end;

  TUI_UserConsentVerifier = class
  public
    { the activation factory's statics interface; raises when WinRT has no such class }
    class function Statics: UI_IUserConsentVerifierStatics; static;
    class function CheckAvailabilityAsync: IAsyncOperation_1__UI_UserConsentVerifierAvailability; static;
    class function RequestVerificationAsync(message: HSTRING): IAsyncOperation_1__UI_UserConsentVerificationResult; static;
  end;

implementation

uses
  SysUtils, ComObj, System.Win.WinRT;

class function TUI_UserConsentVerifier.Statics: UI_IUserConsentVerifierStatics;
begin
  var ClassName := TWindowsString.Create('Windows.Security.Credentials.UI.UserConsentVerifier');
  OleCheck(RoGetActivationFactory(ClassName, UI_IUserConsentVerifierStatics, Result));
end;

class function TUI_UserConsentVerifier.CheckAvailabilityAsync: IAsyncOperation_1__UI_UserConsentVerifierAvailability;
begin
  Result := Statics.CheckAvailabilityAsync;
end;

class function TUI_UserConsentVerifier.RequestVerificationAsync(message: HSTRING): IAsyncOperation_1__UI_UserConsentVerificationResult;
begin
  Result := Statics.RequestVerificationAsync(message);
end;

end.
