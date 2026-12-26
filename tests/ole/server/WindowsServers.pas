unit WindowsServers;

{ Classes of TOleServer for COM classes every Windows has, in the form Delphi's importer writes them; their interfaces
  from the units our importer writes (tests\ole\run.ps1). }

interface

uses
  System.Classes, Winapi.Windows, Winapi.ActiveX, Vcl.OleServer, MSXML2_TLB, Scripting_TLB, Shell32_TLB;

type
  TDOMDocument = class(TOleServer)
  private
    FOnreadystatechange: TNotifyEvent;
    FIntf: IXMLDOMDocument2;
    function GetDefaultInterface: IXMLDOMDocument2;
  protected
    procedure InitServerData; override;
    procedure InvokeEvent(DispID: TDispID; var Params: TVariantArray); override;
  public
    procedure Connect; override;
    procedure Disconnect; override;
    property DefaultInterface: IXMLDOMDocument2 read GetDefaultInterface;
  published
    property Onreadystatechange: TNotifyEvent read FOnreadystatechange write FOnreadystatechange;
  end;

  TDictionary = class(TOleServer)
  private
    FIntf: IDictionary;
    function GetDefaultInterface: IDictionary;
  protected
    procedure InitServerData; override;
  public
    procedure Connect; override;
    procedure Disconnect; override;
    property DefaultInterface: IDictionary read GetDefaultInterface;
  end;

  TShell = class(TOleServer)
  private
    FIntf: IShellDispatch;
    function GetDefaultInterface: IShellDispatch;
  protected
    procedure InitServerData; override;
  public
    procedure Connect; override;
    procedure Disconnect; override;
    property DefaultInterface: IShellDispatch read GetDefaultInterface;
  end;

implementation

procedure TDOMDocument.InitServerData;
const
  CServerData: TServerData = (
    ClassID:   '{88D96A05-F192-11D4-A65F-0040963251E5}';
    IntfIID:   '{2933BF95-7B36-11D2-B20E-00C04F983E60}';
    EventIID:  '{3EFAA427-272F-11D2-836F-0000F87A7782}';
    LicenseKey: nil;
    Version: 500);
begin
  ServerData := @CServerData;
end;

procedure TDOMDocument.Connect;
var
  punk: IUnknown;
begin
  if FIntf = nil then
  begin
    punk := GetServer;
    ConnectEvents(punk);
    Fintf := punk as IXMLDOMDocument2;
  end;
end;

procedure TDOMDocument.Disconnect;
begin
  if FIntf <> nil then
  begin
    DisconnectEvents(FIntf);
    FIntf := nil;
  end;
end;

function TDOMDocument.GetDefaultInterface: IXMLDOMDocument2;
begin
  if FIntf = nil then
    Connect;
  Result := FIntf;
end;

procedure TDOMDocument.InvokeEvent(DispID: TDispID; var Params: TVariantArray);
begin
  case DispID of
    -1: Exit;
    -609: if Assigned(FOnreadystatechange) then
        FOnreadystatechange(Self);
  end;
end;

procedure TDictionary.InitServerData;
const
  CServerData: TServerData = (
    ClassID:   '{EE09B103-97E0-11CF-978F-00A02463E06F}';
    IntfIID:   '{42C642C1-97E1-11CF-978F-00A02463E06F}';
    EventIID:  '';
    LicenseKey: nil;
    Version: 500);
begin
  ServerData := @CServerData;
end;

procedure TDictionary.Connect;
begin
  if FIntf = nil then
    FIntf := GetServer as IDictionary;
end;

procedure TDictionary.Disconnect;
begin
  FIntf := nil;
end;

function TDictionary.GetDefaultInterface: IDictionary;
begin
  if FIntf = nil then
    Connect;
  Result := FIntf;
end;

procedure TShell.InitServerData;
const
  CServerData: TServerData = (
    ClassID:   '{13709620-C279-11CE-A49E-444553540000}';
    IntfIID:   '{D8F015C0-C278-11CE-A49E-444553540000}';
    EventIID:  '';
    LicenseKey: nil;
    Version: 500);
begin
  ServerData := @CServerData;
end;

procedure TShell.Connect;
begin
  if FIntf = nil then
    FIntf := GetServer as IShellDispatch;
end;

procedure TShell.Disconnect;
begin
  FIntf := nil;
end;

function TShell.GetDefaultInterface: IShellDispatch;
begin
  if FIntf = nil then
    Connect;
  Result := FIntf;
end;

end.
