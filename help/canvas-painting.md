# Paint에서 Canvas로 그리기

컨트롤은 자기 창이 없고 폼이 Direct2D로 한 화면을 그립니다. 그래도 `Paint`를 재정의해 `Canvas`에 그리는 델파이 코드는 그대로 동작합니다. 따로 표시할 것은 없습니다.

```pascal
procedure TLevelBar.Paint;
begin
  inherited Paint;                               // 바탕은 Direct2D가 그립니다
  Canvas.Brush.Color := clGreen;
  Canvas.FillRect(Rect(2, 2, FLevel, Height - 2));
  DrawEdge(Canvas.Handle, Edge, EDGE_SUNKEN, BF_RECT);
end;
```

- 그리지 않은 곳에는 뒤에 있는 것이 보입니다.
- `Canvas`에는 이미 그려진 화면이 들어 있습니다. `Pixels`로 읽거나 `PatBlt`로 반전하면 화면에 있는 색을 씁니다.
- `Canvas.Handle`을 Win32 함수에 넘겨도 됩니다.
- 화면 배율이 100%가 아니면 좌표는 그대로 두고 캔버스가 확대합니다. 글자와 선은 또렷합니다. 비트맵은 늘어납니다.
- `TPaintBox.OnPaint`에서도 `Canvas`를 쓸 수 있습니다. `RenderToBitmap`과 `SaveToFile`에도 나옵니다.

`Canvas`를 쓰지 않는 컨트롤은 느려지지 않습니다. 새 컨트롤은 `D2D`로 그리는 편이 빠릅니다. `Canvas`는 그리기 전에 화면을 읽어 오기 때문입니다. `Paint`를 `Canvas`로만 그리는 컨트롤은 나란히 있는 것끼리 한 번에 읽습니다. `inherited Paint`나 `D2D`로 먼저 그린 뒤 `Canvas`를 쓰면 컨트롤마다 따로 읽으므로 두세 배 걸립니다.

## Direct2D와 섞어 그리기

적은 순서대로 겹칩니다. Direct2D로 그리고 `Canvas`로 그린 뒤 다시 Direct2D로 그려도 됩니다. 두 가지만 지키면 됩니다.

- `Canvas.Handle`은 쓸 때마다 읽습니다. 변수에 담아 둔 핸들로 Direct2D 다음에 그리면, 그 그림은 다음에 `Canvas`를 쓰거나 `Paint`가 끝날 때 얹힙니다.
- 글자 크기를 재려고 `Canvas.Handle`에 다른 DC를 잠시 넣었다가 0으로 되돌려도 됩니다. 0은 "넣은 것이 없음"이라, 다음에 `Canvas`를 쓰면 컨트롤에 그립니다. `Paint`는 늘 컨트롤에 그리는 상태로 시작합니다.
- `PaintTarget`도 `Canvas`로 그린 뒤에는 다시 읽습니다.

같은 프레임에 `TD2DCanvas`를 따로 열 때는 `BeginDraw(Canvas.Handle, ...)` 대신 `BeginDraw(Canvas, ...)`를 씁니다. 핸들을 읽지 않으므로 화면을 읽어 오지 않습니다.

## Paint 밖에서 그리기

`OnMouseMove` 같은 곳에서 `Canvas`에 바로 그리면 다음 프레임에 보입니다. 델파이의 창처럼 컨트롤이 다시 그려질 때까지 남습니다.

- 그 컨트롤에 `Invalidate`를 부르거나 크기를 바꾸면 사라집니다. `TGraphicControl`은 부모를 `Invalidate`해도 사라집니다.
- 다른 컨트롤이 다시 그려져도 남습니다.
- 같은 자리를 두 번 반전하면(`DSTINVERT`, `pmNotXor`) 처음 화면으로 돌아옵니다.
- 폼이 아직 한 번도 그려지지 않았으면 아무것도 보이지 않습니다.
- `TControlCanvas`도 `Control`에 정한 컨트롤에 그립니다.

계속 보여야 하는 것은 값을 필드에 두고 `Invalidate`를 부른 뒤 `Paint`에서 그립니다.

## PaintsWithGdi

`Canvas`로 그린다고 `PaintsWithGdi`를 재정의할 필요는 없습니다. `WM_PAINT`를 직접 처리하는 클래스에만 씁니다. `True`이면 컨트롤 전체를 검은 비트맵에 그려 얹으므로 뒤가 비치지 않고, 배율이 높은 화면에서는 흐려집니다.

## 폼을 그림으로, 종이로

`GetFormImage`는 폼의 클라이언트 영역을 새 `TBitmap`으로 돌려줍니다. 부른 쪽이 해제합니다. 폼이 화면에 보이지 않아도 됩니다.

`Print`는 그 그림을 한 쪽에 인쇄합니다. 묻지 않고 바로 인쇄합니다. 프로젝트가 `Vcl.Printers`를 쓰면 `Printer`가 고른 프린터로, 아니면 기본 프린터로 보냅니다.

| `PrintScale` | 크기 |
| --- | --- |
| `poProportional` | 화면에서와 같은 크기(기본값) |
| `poPrintToFit` | 종이에 맞춤 |
| `poNone` | 픽셀 그대로. 프린터에서는 작게 나옵니다 |
