# RTL 주요 타입과 함수

콘솔과 폼에서 같은 계산을 사용하려면 먼저 문자열을 값으로 바꾸고, 계산이 끝난 뒤 표시할 문자열을 만듭니다. 다음 유닛을 사용하는 예제는 [주문 금액 계산기](order-form.md)와 [목록 정리](pascal-cleanup.md)에서 실행해 볼 수 있습니다.

## System.SysUtils

| 호출 | 결과 | 주의할 점 |
|---|---|---|
| `TryStrToInt(Text, N)` | 정수 변환에 성공하면 True, N에 변환한 값 | 성공한 경우에만 N을 읽습니다. 음수도 정수이므로 수량 범위는 별도로 확인합니다. |
| `StrToInt(Text)` | 정수 | 변환 실패 시 EConvertError가 발생합니다. [예외 처리](pascal-failures.md)를 참고하세요. |
| `IntToStr(N)` | 정수의 문자열 표현 | 통화 기호나 천 단위 구분자는 붙지 않습니다. |
| `ExtractFileExt(FileName)` | 마지막 확장자와 앞의 점 | bill.pdf는 .pdf가 됩니다. 확장자가 없으면 빈 문자열입니다. |

## System.Classes와 System.Generics.Collections

문자열을 줄 단위로 다루면 TStringList, 같은 타입의 값을 순서대로 담으면 TList<T>, 키로 조회하려면 TDictionary<K,V>를 고릅니다. 제네릭 목록은 System.Generics.Collections에서 가져옵니다.

```pascal
var Items := autofree TStringList.Create;
Items.Add('Pen');
Items.Add('Book');
if Items.Count > 0 then
  WriteLn(Items[Items.Count - 1]);
```

두 줄을 넣었으므로 Count는 2, 마지막 인덱스는 1이고 Book이 출력됩니다. Clear는 내용을 비웁니다. 목록을 블록 밖으로 반환할 때는 소유자를 먼저 정하고 자동 해제된 객체를 반환하지 마세요.

## 데이터 처리

- 금액을 십진수로 계산할 때는 [System.Decimals의 TDecimal](platform-reference.md#decimal-numbers)을 참고하세요.
- 객체 속성은 [System.ObjectJson](object-json.md)으로 저장하거나 적용합니다.
- 여러 행을 편집하고 변경분을 관리할 때는 [Data.MemoryDataSet](memory-tables.md)을 사용합니다.

[RTL/VCL 레퍼런스](rtl-vcl.md)
