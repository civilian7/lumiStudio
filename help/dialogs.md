# 저절로 닫히는 대화상자

"저장했습니다" 같은 알림은 읽지 않아도 되는 때가 많습니다. 대화상자에 시간을 주면 그 시간이 지난 뒤 저절로 닫힙니다.

## 메시지 상자

끝에 시간(밀리초)을 하나 더 줍니다. 시간을 주지 않은 호출은 전과 같이 사용자가 닫을 때까지 떠 있습니다.

```pascal
uses Vcl.Dialogs, Vcl.MessageDialog;

ShowMessage('저장했습니다', 3000);

case MessageDlg('다시 연결할까요?', mtConfirmation, [mbYes, mbNo], 0, 10000) of
  mrYes: Reconnect;
  mrNo: Close;
  TD_TIMEOUT: WaitAndRetry;      // 아무도 답하지 않았습니다.
end;

if TMessageDialog.Confirm('지금 보낼까요?', 10000) then   // 시간이 다 되면 False
  Send;
```

시간을 받는 것은 `ShowMessage`, `MessageDlg`, `ShowMessageBox`와 `TMessageDialog`의 `Show`, `Confirm`, `YesNoCancel`, `Info`, `Warning`, `Error`입니다. `TTaskDialog.Show`는 다섯째 인수로 받습니다.

저절로 닫히면 결과는 `TD_TIMEOUT`(99)입니다. 어느 단추의 값과도 다르고, 기본 단추를 누른 것으로 치지도 않습니다. 결과를 `<> mrCancel`이나 `<> mrNo`로 견주면 시간이 다 된 것이 "예"로 읽힙니다. `= mrYes`처럼 원하는 답과 견주십시오.

## 직접 만든 대화상자

`TDialog`를 상속한 대화상자는 모두 `Timeout`과 `TimeoutResult`가 있습니다. 폼 디자이너에서 정해도 됩니다. `ShowModal`로 띄웠을 때만 듣습니다.

```pascal
var Dialog := autofree TNoticeDialog.Create(nil);
Dialog.Timeout := 5000;
if Dialog.ShowModal = TD_TIMEOUT then
  StatusLabel.Caption := '알림을 아무도 보지 않았습니다';
```

| 속성 | 뜻 |
|---|---|
| `Timeout` | 닫힐 때까지의 시간(밀리초). 기본 0은 닫히지 않습니다. 떠 있는 동안 값을 주면 그때부터 다시 셉니다. |
| `TimeoutResult` | 저절로 닫혔을 때 `ShowModal`이 돌려줄 값. 기본은 `TD_TIMEOUT`입니다. |

## 남은 시간과 멈추는 때

남은 시간은 "5초 후 닫힘"으로 늘 보입니다. 바닥줄(`TDialogFooter`)이 있으면 단추 사이에, 없거나 자리가 모자라면 창 제목 뒤에 붙습니다. 끝나면 제목은 원래대로 돌아갑니다.

- 사용자가 그 대화상자에서 키를 누르거나 클릭하면(휠 포함) 더 세지 않고 표시도 지웁니다. 그 뒤로는 사용자가 닫을 때까지 떠 있습니다. 마우스가 지나가는 것으로는 멈추지 않습니다.
- 위에 다른 모달 대화상자가 떠 있는 동안은 세지 않습니다. 그것이 닫히면 남은 시간부터 이어서 셉니다.
- `OnCloseQuery`가 닫지 못하게 하면 창은 그대로 있고 더 세지 않습니다.

중단·무시 단추가 있는 메시지 상자와 메인 스레드가 아닌 곳에서 띄운 메시지 상자는 Windows의 상자로 나옵니다. 여기서도 시간과 결과는 같고, 남은 시간은 제목 뒤에 보입니다.

`TWebView`가 든 대화상자에서는 웹 페이지 안을 누르거나 치는 것을 알아채지 못합니다. 그런 대화상자에는 `Timeout`을 주지 마십시오.
