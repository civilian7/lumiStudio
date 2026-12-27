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
