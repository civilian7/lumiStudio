# Dialogs that close by themselves

A notice such as "Saved" often needs no answer. Give a dialog a time and it closes by itself when the time is up.

## Message boxes

Add the time, in milliseconds, as the last argument. A call without it stays until the user closes it, as before.

```pascal
uses Vcl.Dialogs, Vcl.MessageDialog;

ShowMessage('Saved', 3000);

case MessageDlg('Connect again?', mtConfirmation, [mbYes, mbNo], 0, 10000) of
  mrYes: Reconnect;
  mrNo: Close;
  TD_TIMEOUT: WaitAndRetry;      // nobody answered
end;

if TMessageDialog.Confirm('Send it now?', 10000) then   // False when the time is up
  Send;
```

`ShowMessage`, `MessageDlg`, `ShowMessageBox` and the `Show`, `Confirm`, `YesNoCancel`, `Info`, `Warning` and `Error` methods of `TMessageDialog` take a time. `TTaskDialog.Show` takes it as its fifth argument.

A box that closed by itself returns `TD_TIMEOUT` (99). No button has that value, and the default button does not count as pressed. A comparison such as `<> mrCancel` or `<> mrNo` would read the time running out as a yes: compare with the answer you want, `= mrYes`.

## Your own dialogs

Every dialog descended from `TDialog` has `Timeout` and `TimeoutResult`. You can also set them in the form designer. They work only for a dialog shown with `ShowModal`.

```pascal
var Dialog := autofree TNoticeDialog.Create(nil);
Dialog.Timeout := 5000;
if Dialog.ShowModal = TD_TIMEOUT then
  StatusLabel.Caption := 'Nobody saw the notice';
```

| Property | Meaning |
|---|---|
| `Timeout` | The time until it closes, in milliseconds. 0, the default, never closes it. Set while the dialog is open, it counts from then on. |
| `TimeoutResult` | What `ShowModal` returns when the dialog closed by itself. The default is `TD_TIMEOUT`. |

## The time left, and when counting stops

The time left is always shown, as "Closing in 5 s". It stands between the buttons of the footer (`TDialogFooter`); without a footer, or without room in it, it follows the window title. The title is put back afterwards.

- A key, a click or the wheel in the dialog stops the counting and removes the text. From then on the dialog stays until the user closes it. The pointer passing over it does not stop anything.
- Time spent under another modal dialog is not counted. When that one closes, counting goes on with the time that was left.
- When `OnCloseQuery` refuses, the dialog stays and is not counted any more.

A message box with Abort or Ignore, or one shown from a thread other than the main one, is Windows' own box. The time and the result are the same there, and the time left follows the title.

In a dialog with a `TWebView`, clicks and typing inside the web page are not noticed. Do not give such a dialog a `Timeout`.
