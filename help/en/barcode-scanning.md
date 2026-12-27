# Barcode scanners

Put a `TBarcodeScanner` on a form and what is scanned comes to `OnScan`, wherever the focus is. The characters are not typed into a control, and the Enter that a scanner sends last does not press the default button. It is on the **Additional** page of the palette.

```pascal
procedure TForm1.BarcodeScanner1Scan(ASender: TObject; const AScan: TBarcodeScan;
  var AAccept: Boolean; var AReply: string);
begin
  AAccept := AddProduct(AScan.Text);   // False: the sound of refusal
end;
```

`AScan` holds the text (`Text`), the kind of barcode (`Kind`, when the scanner says it) and which scanner it was (`Device`).

## Choosing a connection

The same scanner can be connected in several ways, by its settings. All of them come to `OnScan`, and `AScan.Source` says which it was.

| Name in the scanner's manual | Supported | What to do |
|---|---|---|
| USB HID Keyboard, Keyboard Wedge, USB-KBD, HID-KBW, Bluetooth HID | Yes | Works as it is. [Registering](#registering) the scanner is recommended. |
| USB COM, USB CDC, USB Serial, Virtual COM, RS-232, Bluetooth SPP | Yes | Set `Port` to a name such as `COM3`. |
| USB HID POS | Yes | Add `bssPointOfService` to `Connections`. |
| A scanner with a Windows (Point of Service) driver | Yes | Add `bssPointOfService`. |
| TCP/IP, Ethernet (fixed scanners) | Yes | Set `NetworkAddress` to an address such as `192.168.0.50:2005`. |
| OPOS, JavaPOS, IBM Hand-held, IBM Table-top, USB-OEM, SurePOS | No | These need the maker's driver. Change to one of the above. |
| SNAPI, SSI and other protocols of one maker | No | These need the maker's SDK. Change to one of the above. |

You change the connection by scanning a setting barcode from the chapter "USB Device Type" or "Interface" of the scanner's manual. Unplug the cable and plug it in again afterwards.

- To begin with, keep the keyboard connection and register the scanner. No setting barcode is needed.
- If Korean in QR codes or the separators of GS1 codes must be right, or many codes are scanned in quick succession, a serial port or HID POS is better. No keys are involved, so the keyboard layout, the input method and the focus do not matter.
- If you need the kind of barcode (`Kind`), use HID POS, or let the scanner send AIM identifiers and turn `ReadAim` on.
- Without a scanner, [use a phone](phone-link.md#scanning-barcodes-with-a-phone). It comes to the same `OnScan`.
- On a remote desktop, use `Prefix` with a keyboard scanner, or pass the COM port on in the settings of the remote connection and use the serial port.

`TBarcodeScanner.Devices` gives the keyboards, serial ports and HID POS scanners that are connected now, for a settings screen to choose from. `AScan.Device` tells several scanners apart.

### Serial ports

```pascal
BarcodeScanner1.BaudRate := 9600;    // a virtual port of USB does not look at it
BarcodeScanner1.Port := 'COM3';
```

The name of the port is in Device Manager under "Ports (COM & LPT)". A barcode ends with Enter (CR), a line feed (LF) or ETX; when the scanner sends none of them, it ends after a quarter of a second of silence. Korean is read both as UTF-8 and as EUC-KR (CP949). Several forms may name the same port.

### HID POS

Windows knows these as scanners. They are found by themselves, several at once, and are in Device Manager as "POS HID Barcode scanner". Only one program at a time can use one, so this is off by default. This program takes a scanner while it is in front, and gives it to another program that asks once it is not.

### Network

When the scanner is the server, `NetworkAddress` is its address and port. When the scanner is set to connect to the PC, turn `NetworkListens` on and give only the port, such as `:5000`. Windows may then ask about the firewall, and anyone who reaches the port can send scans, so do this only on a network you trust. Many fixed scanners come with TCP/IP output turned off; turn it on in the maker's setup program.

### When it is disconnected

If the cable is pulled out or the scanner is switched off, the component waits and connects again by itself. Use `OnConnectionChange` to show it.

```pascal
procedure TForm1.BarcodeScanner1ConnectionChange(ASender: TObject; AConnection: TBarcodeScanSource);
begin
  if BarcodeScanner1.ConnectionState(AConnection) = ccsReady then
    StatusLabel.Caption := ''
  else
    StatusLabel.Caption := BarcodeScanner1.ConnectionStateText(AConnection);
end;
```

Keyboard scanners are not told of by this event. Ask `ConnectionState(bssKeyboard)` whether a registered one is plugged in.

## Scanners that are keyboards

A scanner that types as soon as it is plugged in or paired is a keyboard to Windows. There are three ways to tell it from a person, the surest first.

| Way | What to do | Limits |
|---|---|---|
| Register the scanner | The program calls `Learn`, and you scan once. | Not on a remote desktop, where all keyboards are one. |
| A first character (`Prefix`) | Set the scanner to send a character of your choice first. | You scan a setting barcode from the scanner's manual. |
| Speed (`GuessBySpeed`) | Nothing. | A guess, so it is off by default. While Korean is being typed, the characters stay in the control as well. |

### Registering

One scan tells which device it is, how fast it sends and what it puts before and after the text. Nothing of the barcode is kept. Every PC has a scanner of its own, so store the result in the program's settings, not in the form, and use it again at the next start.

```pascal
procedure TForm1.RegisterButtonClick(ASender: TObject);
begin
  StatusLabel.Caption := 'Scan any barcode.';
  TBarcodeScanner.Learn(
    procedure(AFound: TScannerKeys)
    begin
      if not AFound.Found then
        Exit;                              // 30 seconds are over, or Esc
      BarcodeScanner1.UseKeys(AFound);
      SaveSetting('Scanner', AFound.AsText);
    end);
end;

procedure TForm1.FormCreate(ASender: TObject);
begin
  BarcodeScanner1.UseKeys(TScannerKeys.FromText(LoadSetting('Scanner')));
end;
```

A registered scanner is read as the barcode has it, whatever the input method, Caps Lock and its speed are. In return, its characters go into no control of this program. A scan on a screen without a component to take it makes a sound and is dropped, and a scan while a message box is open does not answer the question.

Until the scan, keys do not reach the program. For a scanner no faster than a person, or one that sends an ordinary character such as `~` first, show a barcode on the screen and pass its text as the second argument of `Learn`: what comes before and after that text is the prefix and the suffix.

A scanner is registered by its model, unless the PC has two keyboards of that model. Another USB socket or another scanner of the model needs no new registration. To forget all scanners, set `TBarcodeScanner.KeyboardDevices` to `nil`.

### A first character

Use it where devices cannot be told apart, as on a remote desktop. Ctrl+B (`#2`, STX) is the best choice, as nobody types it. An ordinary character such as `~` appears `KeyInterval` (50 milliseconds by default) late when a person types it. With the Korean input method on, a letter typed within 50 milliseconds after it can come out in English.

A key that comes later than `KeyInterval` after the one before is taken for a person's. Raise it for a slow wireless scanner. It does not matter for a registered one.

### When the text is wrong

| What you see | What to change |
|---|---|
| Korean letters in the text | Register the scanner, or set a first character. |
| Capitals and small letters are swapped | The scanner follows Caps Lock itself. Turn `IgnoreCapsLock` off. |
| Signs, or Y and Z, are swapped | Windows and the scanner have different keyboards. If the scanner's is the American one, set `Layout` to `slAmerican`. |
| Korean in a QR code is missing or garbled | A keyboard has no key for a whole Korean letter, and scanners differ in what they do. One that sends Alt and digits is read when it is registered. If yours sends nothing, use a connection that is not a keyboard. |
| The end is missing | The code has a Tab in it. Take `bekTab` out of `EndKeys`. |

A scanner that sends the separator of GS1 codes (GS) as Ctrl+] gives `#29` in the text. If yours leaves it out, look for a setting called "FNC1" or "GS" in its manual.

### What a person types is not kept

Only keys that came to this program's windows are seen, and none while another program is in front. Keys that are held for a moment, to see whether a prefix or a fast run is a scan, are given back in order and erased if it is not. Nothing is written to a file or a log. In a password control the prefix and the speed are not looked at, and every key goes straight on. Only a registered scanner comes to `OnScan` there, too.

## Several forms

With one component on each form, that of the form in front is told. One on a data module is told when the form in front has none.
