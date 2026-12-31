unit Vcl.PhoneScanner;

{ A phone as a barcode scanner: its user takes pictures of barcodes on the page of a TPhoneLink, and they come to OnScan
  as a hand scanner's do - to the component on the form in front.

    PhoneScanner1.Link := PhoneLink1;     // with TPhoneLinkView to show the address
    PhoneLink1.Start;

  Nothing is installed on the phone. The page takes a still picture for each barcode: a browser gives no live camera to a
  page over HTTP. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Net.PhoneLink,
  System.Barcode.Scan,
  Vcl.BarcodeScanner;
{$ENDREGION}

type
  /// <summary>Takes a barcode scanned with a phone as if a barcode scanner had read it.</summary>
  TPhoneScanner = class(TCustomBarcodeScanner)
  private
    FLink: TPhoneLink;
    procedure SetLink(AValue: TPhoneLink);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  Sources: TBarcodeScanSources; override;
    { ADevice: KeyOf the link }
    function  Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean; override;
  public
    destructor Destroy; override;
  published
    { Several scanners may have the same one, a form each. Adds plaBarcodes to its Accepts, so it is to be set before the
      link starts. The Device of a scan is the phone's name, as its user gave it, or its address }
    property Link: TPhoneLink read FLink write SetLink;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Winapi.Windows;
{$ENDREGION}

var
  Linked: TList<TPhoneScanner>;

function KeyOf(ALink: TPhoneLink): string;
begin
  Result := IntToHex(UInt64(Pointer(ALink)), 16);
end;

function TakeBarcode(ALink: TPhoneLink; const ABarcode: TPhoneBarcode; out AReply: string): TPhoneBarcodeAnswer;
begin
  AReply := '';
  Result := pbaNobody;
  { a link whose events are on the server's threads has no screen }
  if GetCurrentThreadId <> MainThreadID then
    Exit;
  var Receiver := TCustomBarcodeScanner.ReceiverOf(bssPhone, KeyOf(ALink));
  if Receiver = nil then
    Exit;

  var Told := Default(TBarcodeScan);
  Told.Text := ABarcode.Text;
  Told.Kind := ABarcode.Kind;
  Told.Source := bssPhone;
  Told.Device := if ABarcode.PhoneName <> '' then ABarcode.PhoneName else ABarcode.PeerAddress;
  Result := if Receiver.Scan(Told, AReply) then pbaTaken else pbaRefused;
end;

destructor TPhoneScanner.Destroy;
begin
  SetLink(nil);
  inherited;
end;

procedure TPhoneScanner.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FLink) then
    SetLink(nil);
end;

procedure TPhoneScanner.SetLink(AValue: TPhoneLink);
begin
  if AValue = FLink then
    Exit;
  { the form file has the link's Accepts itself. Raises when the link is listening without barcodes }
  if Assigned(AValue) and not (csLoading in ComponentState) then
    AValue.Accepts := AValue.Accepts + [plaBarcodes];

  if Assigned(FLink) then
  begin
    FLink.RemoveFreeNotification(Self);
    Linked.Remove(Self);
    var IsLast := True;
    for var Other in Linked do
      IsLast := IsLast and (Other.FLink <> FLink);
    if IsLast then
      FLink.BarcodeTaker := nil;
    if Linked.Count = 0 then
      FreeAndNil(Linked);
  end;
  FLink := AValue;
  if Assigned(FLink) then
  begin
    if Linked = nil then
      Linked := TList<TPhoneScanner>.Create;
    Linked.Add(Self);
    FLink.FreeNotification(Self);
    FLink.BarcodeTaker := @TakeBarcode;
  end;
end;

function TPhoneScanner.Sources: TBarcodeScanSources;
begin
  Result := if Assigned(FLink) then [bssPhone] else [];
end;

function TPhoneScanner.Hears(ASource: TBarcodeScanSource; const ADevice: string): Boolean;
begin
  Result := inherited Hears(ASource, ADevice) and (ADevice = KeyOf(FLink));
end;

end.
