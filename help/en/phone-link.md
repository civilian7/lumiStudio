# Phone link

`TPhoneLink` receives photos and text from a phone on the same Wi-Fi, and hands files and text from the PC out to it. Nothing is installed on the phone. The PC opens one address, and the phone reads a QR code with its camera and opens that address in its browser. Nothing goes over the internet.

`TPhoneLinkView` is the control that shows the QR code of that address, the address and the state of the connection on a form. Both are on the **Internet** page of the palette.

## Using it

1. Drop a `TPhoneLink` and a `TPhoneLinkView` on the form, and set the view's `Link` to the link.
2. Say where things go. With a folder in `SaveFolder`, photos are saved there. To handle them yourself, use `OnPhotoReceived` and `OnTextReceived`.
3. Call `Start` to begin receiving and `Stop` to end.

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
  AReply := 'Received';
end;
```

Nothing is open before `Start` is called. There is no "on" property that a form file stores.

## Receiving

| Property or event | Meaning | Default |
|---|---|---|
| `Accepts` | What is taken: `plaPhotos`, `plaText`, `plaBarcodes` | photos and text |
| `SaveFolder` | The folder photos are saved in. Empty: they are not saved, only given to the event. | empty |
| `PhotoFormats` | The photo formats that are taken: JPEG, PNG, WebP, HEIC | all four |
| `MaxPhotoSize` | The largest photo, in bytes | 20 MB |
| `MaxPhotos` | Photos taken while it is open once | 100 |
| `MaxTextSize` | The largest text, in UTF-8 bytes | 256 KB |
| `MaxTexts` | Texts taken while it is open once | 100 |
| `PhotoMaxSide` | When not 0, the phone shrinks the longer side to this many pixels and sends a JPEG. | 0 |
| `OnPhotoReceived` | A photo was received | |
| `OnTextReceived` | A text was received | |
| `OnConnected` | A phone opened the page | |

Setting `AAccept` to `False` in an event means it was not taken (a saved file is deleted), and the phone is told so. What you put in `AReply` is shown on the phone.

In `TPhonePhoto`, `FileName` is where it was saved, `Content` its bytes, and `Extension` the extension found from its content. `SentName` is the file's name on the phone: show it if you like, but do not build a path from it.

The events are called on the main thread. A program without a message loop turns `EventsOnMainThread` off, and they are called on the server's threads, one at a time.

## Scanning barcodes with a phone

Without a hand scanner, a phone can be one. "Scan a barcode" on the phone's page takes a picture, the PC reads the barcode, and the phone shows at once what it was and what the program answered. The picture is not kept.

1. Put a `TPhoneLink`, a `TPhoneLinkView` and a `TPhoneScanner` on the form, and set the `Link` of the view and of the scanner. This adds `plaBarcodes` to the link's `Accepts`.
2. To take barcodes only, remove `plaPhotos` and `plaText` from `Accepts`.
3. Call `Start`.

```pascal
procedure TForm1.PhoneScanner1Scan(ASender: TObject; const AScan: TBarcodeScan;
  var AAccept: Boolean; var AReply: string);
begin
  AAccept := FindProduct(AScan.Text);
  AReply := if AAccept then ProductName + ', in stock: ' + IntToStr(Stock) else 'No such product.';
end;
```

`OnScan` is that of `TBarcodeScanner` ([Barcode scanners](barcode-scanning.md)), so one handler can serve both. Put a `TPhoneScanner` on each form with the same `Link`, and the form in front is told. When no form takes barcodes, the phone says so.

- When there are several barcodes on a picture, the phone shows them as buttons to choose from. The program gets only the chosen one.
- A barcode that cannot be read is typed in. `AScan.Kind` is `bkUnknown` then.
- Several phones can scan together. The name given on the phone's page comes as `AScan.Device`. Its user made it up, so it proves nothing about who it is.
- What is sent again because the Wi-Fi was lost counts once. A new picture counts anew.
- The link closes after 30 minutes. Raise `SessionMinutes` for long work such as stocktaking.
- `BarcodeKinds` says which kinds are read. A program without a screen uses the link's `OnBarcode` instead of `TPhoneScanner`.

There is no live scanning by pointing the camera: a phone's browser does not open the camera for a page that is not HTTPS.

Where there is no Wi-Fi, or one that keeps devices apart such as a guest network, turn on "Mobile hotspot" in the Windows settings, connect the phone to it, and set `Host` to the hotspot's address (usually `192.168.137.1`).

What is sent is not encrypted. Do not put personal data such as a customer's name or phone number into `AReply`.

## Handing out

```pascal
PhoneLink1.OfferFile('C:\Reports\2026-12.pdf', 'December report.pdf');
PhoneLink1.OfferText('Account 123-45-67890', 'Account');
```

What is offered appears in a list on the phone's page. `RemoveOffer` and `ClearOffers` take it back. Apart from what is offered this way, the phone can read nothing on the PC.

## Address and port

- `Host` is the PC address to open. Empty, it is the first of `PhoneLinkAddresses` (Wi-Fi, then wired, then virtual adapters). When the PC has several addresses, get the list from `PhoneLinkAddresses` and let the user choose.
- With `Port` 0, a free port from 48210 to 48229 is used. The port of the last time (`PreferredPort`) is tried first, so the port stays when it is opened again. To keep it between runs of the program, store `ActivePort` and put it into `PreferredPort`.
- `Url` is the address the phone opens. Its last part is a token made anew at each `Start`. To keep the same address, turn `KeepToken` on, store `Token` and put it back.
- The first time, Windows Firewall may ask whether to allow it. It has to be allowed on "Private networks" for the phone to get in.

## Security

Anyone on the same network can try to connect to this address. This is what stands in the way:

- Without the token in the address (128 random bits) there is no page and nothing is received. A large upload sent without the token is refused before its body is received.
- It never opens on all addresses (0.0.0.0), only on the one that was chosen. With `LocalNetworkOnly` on, only connections from private network addresses are accepted.
- Size and count are limited, and a photo's format is found from its content, not from its name.
- The PC makes the name of a saved file (`phone-date-time-random.jpg`). The name the phone sent is never part of a path.
- After `SessionMinutes` (30 by default) it closes by itself. With 0 it stays open until `Stop`.

Some limits remain:

- It is HTTP without encryption. Someone who can listen to the traffic on that network can see the token in the address and what is sent. Do not use it on public Wi-Fi.
- Whoever knows the token can send. Do not share a screen that shows the QR code, and do not keep a picture of it.
- A received photo is not checked for being safe. Only its format is.

## The view

`TPhoneLinkView` only shows. Turn `ShowAddress` off to hide the address in letters, `ShowStatus` off to hide the state lines. The QR code is black on white whatever the theme.

## Packages

| Package | Unit |
|---|---|
| `phonelink` | `Net.PhoneLink` (`TPhoneLink`), without a screen |
| `vclphonelink` | `Vcl.PhoneLinkView` (`TPhoneLinkView`), `Vcl.PhoneScanner` (`TPhoneScanner`) |

An application only names the unit in its `uses`. If you split an application into packages of its own and write their `requires`, add `phonelink` to the one that uses `Net.PhoneLink`. The unit used to be in `netserver`, so a package that names only `netserver` now stops with `LUMI0087`. Add `phonelink`; `netserver` can go unless the package uses the HTTP server itself.
