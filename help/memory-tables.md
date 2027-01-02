# 메모리 테이블과 변경 저장

`TMemoryTable`은 행을 메모리에 두고 무엇이 바뀌었는지 기억하는 데이터셋입니다. 팔레트의 **Data Access**에 있습니다. 조회한 행을 받아 화면에서 고치게 한 뒤, 바뀐 행만 한 번에 데이터베이스에 저장하거나 다른 프로그램에 보낼 때 씁니다. 델파이의 `TClientDataSet`을 쓰던 화면은 이것으로 옮깁니다. 공급자(`TDataSetProvider`)는 없고, 읽기와 저장은 `TQuery`가 맡습니다.

`dbrtl` 패키지의 `Data.MemoryDataSet` 유닛을 사용합니다. 콘솔 프로젝트에서는 `vcldb` 없이도 `TMemoryTable`을 쓸 수 있습니다. 기존 코드와 폼에서 쓰던 `TMemTable`과 `TMemoryDataSet`은 별칭으로 남아 있습니다. 폼을 다시 저장하면 `TMemoryTable`로 기록됩니다.

열은 `FieldDefs`에, 초기 데이터는 `Rows`에 지정합니다. `AddField`나 `DeleteField`로 열을 변경하면 `FieldDefs`에도 반영됩니다. 필드 정의가 그대로면 테이블을 닫았다가 다시 열어도 행이 유지됩니다. 기존 코드에서 `Schema`, `DesignRows`, `CaptureDesignData`를 사용했다면 해당 멤버가 없어졌으므로 필드 정의와 초기 행을 지정하는 부분을 수정하세요.

## 읽고, 고치고, 저장하기

폼에 `TMemoryTable` 하나와 저장할 테이블을 아는 `TQuery` 하나를 놓습니다. `TQuery`는 열지 않아도 됩니다.

```pascal
GoodsQuery.Database := MainDatabase;
GoodsQuery.SQL.Text := 'select id, name, price from goods where kind = :kind';
GoodsQuery.TableName := 'goods';

GoodsTable.UpdateDataSet := GoodsQuery;       // 인스펙터에서도 정합니다

GoodsQuery.Open;
GoodsTable.Data := GoodsQuery.Data;           // 행을 받습니다
GoodsQuery.Close;

// 사용자가 화면에서 고친 뒤
if GoodsTable.ChangeCount > 0 then
  GoodsTable.ApplyUpdates;
```

`ApplyUpdates`는 바뀐 행을 한 트랜잭션으로 저장합니다. 고치던 행은 먼저 `Post`합니다. INSERT, UPDATE, DELETE 문은 `TableName`과 그 테이블의 기본 키로 만들고, 바뀐 열만 씁니다. 다른 문장을 쓰려면 `TQuery`의 `SQLInsert`, `SQLUpdate`, `SQLDelete`에 적습니다. 서버가 매긴 키는 저장한 뒤 행에 들어옵니다.

기본 키는 처음 저장할 때 한 번 데이터베이스에 묻습니다. 기본 키가 없는 테이블이나 뷰, 동의어(synonym)는 행 하나를 가리키는 열을 `KeyFields`에 적습니다(`'code'`, 여러 열이면 `'doc;line'`). 적지 않으면 저장하기 전에 예외가 납니다. 고유 색인이 있어도 대신 쓰지 않습니다. 키 열은 데이터셋에 있어야 하므로 `SELECT`에 넣습니다.

새 행에서 값을 넣지 않은 필드는 INSERT 문에 쓰지 않습니다. 그 열에는 데이터베이스의 기본값(`DEFAULT`)이 들어가고, 저장한 뒤 행에도 보입니다. NULL을 저장하려면 `FieldByName('qty').Clear`처럼 일부러 비웁니다. `OnNewRecord`에서 비워도 됩니다. `SQLInsert`를 직접 적었으면 값을 넣지 않은 필드의 파라미터는 NULL입니다.

SQL Server와 MySQL에서는 기본값을 읽는 `SELECT`가 새 행마다 하나씩 더 나갑니다. 많은 행을 넣고 다시 보지 않는 가져오기 프로그램에서는 `TQuery`나 `TTable`의 `FetchDefaults`를 끄십시오. 데이터베이스에는 기본값이 그대로 들어가고, 행의 그 필드만 비어 보입니다. 키 필드와 서버가 매긴 번호는 꺼도 읽습니다. PostgreSQL, Oracle, SQLite, MariaDB 10.5 이상에서는 `INSERT` 문이 기본값을 함께 돌려주므로 끌 필요가 거의 없습니다.

identity, serial, `AUTO_INCREMENT` 열은 값을 넣지 않으면 서버가 번호를 매깁니다. 값을 넣으면 그 값을 저장합니다.

새 행의 처음 값은 필드의 `DefaultExpression`에 적을 수도 있습니다. `Append`나 `Insert`를 부르면 `OnNewRecord`보다 먼저 들어갑니다.

```pascal
OrdersQuery.FieldByName('status').DefaultExpression := '''new''';       // 인스펙터에는 'new'
OrdersQuery.FieldByName('made').DefaultExpression := 'NOW';
OrdersQuery.FieldByName('due').DefaultExpression := 'CURRENT_DATE + 7';
```

- 글자는 작은따옴표로 묶습니다. 숫자, `TRUE`, `FALSE`, `NULL`과 사칙 계산을 쓸 수 있습니다.
- 함수는 `NOW`, `CURRENT_DATE`, `CURRENT_TIME`, `NEWGUID()`와 `Filter`에서 쓰는 함수입니다. 식은 프로그램에서 셈하므로 데이터베이스의 함수는 쓸 수 없습니다.
- 다른 필드는 쓸 수 없습니다. 다른 필드로 정하는 값은 `OnNewRecord`에서 넣습니다.
- 넣은 값이므로 INSERT 문에 들어가고, 데이터베이스의 기본값보다 먼저입니다. 마스터에서 온 키는 바꾸지 않습니다.
- 사용자가 아무것도 고치지 않은 새 행은 처음 값이 있어도 저장하지 않고 버립니다.
- 식이 틀렸거나 값이 필드에 맞지 않으면 `Append`에서 필드 이름이 든 예외가 나고, 새 행은 생기지 않습니다.

`TQuery`, `TTable`, `TMemoryTable`, `TRestDataSet`에서 모두 같습니다. 계산 필드와 룩업 필드에는 `DefaultExpression`이 적용되지 않습니다.

필드의 `OnValidate`에서는 새 값을 검사합니다. 값이 필드에 들어가기 전에 부르고, 예외를 내면 값은 바뀌지 않고 `OnChange`도 부르지 않습니다. 이벤트 안에서 읽는 필드 값은 새 값입니다.

```pascal
procedure TOrderForm.AmountValidate(Sender: TField);
begin
  if Sender.AsCurrency < 0 then
    raise EDatabaseError.Create('금액은 0 이상이어야 합니다.');
end;
```

식 하나로 되는 검사는 `CustomConstraint`에 적습니다. 디자이너에서도 적을 수 있습니다.

```pascal
OrdersQuery.FieldByName('discount').CustomConstraint := 'x >= 0 and x < 100';
OrdersQuery.FieldByName('discount').ConstraintErrorMessage := '할인율은 0 이상 100 미만입니다.';

var Period := OrdersQuery.Constraints.Add;      // 레코드 전체의 조건
Period.CustomConstraint := 'ends_on >= starts_on';
Period.ErrorMessage := '끝나는 날이 시작하는 날보다 빠릅니다.';
```

- 필드의 조건은 값을 넣을 때와 `Post`할 때 봅니다. `Constraints`의 조건은 `Post`할 때 봅니다.
- 식은 `Filter`와 같습니다. 필드의 조건에서는 필드가 아닌 이름 하나(위의 `x`)가 그 필드의 값입니다.
- SQL의 CHECK처럼, 비교하는 값이 NULL이면 통과합니다. 비우지 못하게 하려면 필드의 `Required`를 켜거나 `x IS NOT NULL`이라고 적습니다.
- 읽지 못하는 식은 필드 이름과 식이 든 예외가 납니다. 검사하지 않고 넘어가지 않습니다.
- 불러온 행은 검사하지 않습니다. 그 행을 고쳐 `Post`할 때 검사합니다.
- `ImportedConstraint`는 서버의 SQL이라 보관만 하고 검사하지 않습니다.

`Required`를 켠 필드가 비어 있으면 `Post`에서 예외가 납니다. `TRestDataSet`에서는 서버의 계약이 필수라고 한 필드라도 건드리지 않았으면 통과합니다. 번호나 기본값을 서버가 채우기 때문입니다. 값을 지웠으면 막습니다.

## 식으로 필드 값 계산하기

데이터셋을 닫은 상태에서 영구 필드의 `FieldKind`를 `fkCalculated` 또는 `fkInternalCalc`로 지정하고 `TField.CalcExpression`에 식을 입력합니다. 예를 들어 현재 행의 단가(`Price`)와 수량(`Qty`)을 곱한 금액으로 정렬하려면 다음과 같이 설정합니다. 이 경우 다음 절의 이벤트 핸들러는 생략할 수 있습니다.

```pascal
LinesTotal.FieldKind := fkInternalCalc;
LinesTotal.CalcExpression := 'Price * Qty';
```

식은 `Filter`와 같은 문법과 함수를 사용합니다. 불리언 필드에는 `Qty > 0 AND Price IS NOT NULL`처럼 조건을 쓸 수 있습니다. 같은 행에 있는 다른 계산식 필드도 선언 순서와 관계없이 참조할 수 있습니다. 위 예제에서 단가나 수량이 `NULL`이면 결과도 `NULL`입니다. 숫자는 필드의 소수 자릿수에 맞춰 반올림하고 문자열은 `Size`까지 잘라냅니다.

식이 잘못됐거나 순환 참조가 있거나 필드 종류가 맞지 않으면 데이터셋을 열 때 필드 이름이 포함된 `EDatabaseError`가 발생합니다. `OnCalcFields`도 지정했다면 식을 계산한 뒤에 실행되므로 결과를 변경할 수 있습니다.

## 저장하는 계산 필드

`fkCalculated` 필드는 볼 때마다 셈하므로 정렬이나 합계에 쓸 수 없습니다. `FieldKind`를 `fkInternalCalc`로 하면 셈한 값을 행에 함께 둡니다. 정렬, 필터, `Aggregates`에 쓸 수 있습니다.

```pascal
procedure TOrderForm.LinesCalcFields(DataSet: TDataSet);
begin
  if DataSet.State = dsInternalCalc then
    LinesTotal.AsCurrency := LinesPrice.AsCurrency * LinesQty.AsInteger;   // 저장하는 계산 필드
end;
```

- `OnCalcFields`는 `State`가 `dsInternalCalc`일 때와 `dsCalcFields`일 때 따로 옵니다. 앞에서는 `fkInternalCalc` 필드만, 뒤에서는 `fkCalculated` 필드만 바꿀 수 있습니다.
- 행의 필드가 바뀔 때, 행을 불러오거나 새로 고칠 때 다시 셈합니다.
- 변경 사항이 아니므로 서버에 보내지 않습니다.
- `TMemoryTable`, `TQuery`, `TTable`, `TJsonDataSet`, `TRestDataSet`에서 같습니다. 뒤의 둘에는 `Aggregates`가 없습니다.
- `TJsonDataSet`과 `TRestDataSet`은 셈한 값을 JSON 배열에 넣지 않습니다. 서버가 같은 이름의 값을 보내도 `OnCalcFields`가 셈한 값을 보이고, 그 값은 돌려보내지 않습니다.

- 화면에서 고친 값과 프로그램에서 대입한 값, `Clear`를 모두 검사합니다. `DisableControls` 중에도 부르고, 메모와 BLOB 필드에서도 부릅니다.
- 행을 불러오거나 `Data`, 델타를 넣을 때, 검색 키를 적을 때, `DefaultExpression`이 처음 값을 넣을 때는 부르지 않습니다. 계산 필드(`fkCalculated`)와 룩업 필드에서도 부르지 않습니다.
- 데이터 컨트롤에서 거부되면 포커스와 친 글이 그 컨트롤에 남습니다. 격자에서는 셀이 열린 채로 남습니다. Esc를 누르면 필드의 값으로 돌아가고 다른 칸으로 갈 수 있습니다.
- 여러 필드를 함께 보는 검사는 `BeforePost`에서 합니다.

| 부르는 법 | 저장하지 못한 행이 있으면 |
|---|---|
| `ApplyUpdates` | 모두 되돌리고 예외를 냅니다. 변경은 그대로 남습니다. |
| `ApplyUpdates(0)` | 모두 되돌리고 1을 돌려줍니다. 변경은 그대로 남습니다. |
| `ApplyUpdates(10)` | 10건까지는 건너뛰고 나머지를 저장합니다. 저장하지 못한 행만 변경으로 남고, 돌려주는 값이 그 수입니다. 10건을 넘으면 모두 되돌립니다. |
| `ApplyUpdates(-1)` | 한도 없이 되는 행을 모두 저장합니다. 저장하지 못한 행만 변경으로 남고, 돌려주는 값이 그 수입니다. |

숫자의 뜻은 델파이와 같습니다. `TQuery`와 `TTable`에서 바로 부르는 `ApplyUpdates(-1)`과 `ApplyDelta(…, -1)`은 다릅니다. 거기서 -1은 기본값이고, 첫 오류에서 모두 되돌리고 예외를 냅니다.

저장하지 못한 까닭은 `TQuery`의 `OnReconcileError`로 옵니다. `raCancel`은 그 행을 원래 값으로 되돌리고, `raSkip`은 변경으로 남깁니다.

```pascal
procedure TGoodsForm.GoodsQueryReconcileError(ASender: TObject; const ADelta: TDeltaRecord;
  const AError: string; var AAction: TReconcileAction);
begin
  Problems.Add(AError);
  AAction := raSkip;
end;
```

Oracle과 PostgreSQL에서도 `TableName`과 필드 이름은 SQL에 쓰는 이름 그대로 적으면 됩니다. `goods`는 Oracle에서 `GOODS`로 읽습니다. `"Goods"`처럼 큰따옴표로 묶어 만든 테이블은 대소문자까지 똑같이 적습니다. 그 이름의 테이블이 있으면 그것을 먼저 씁니다.

다른 스키마나 데이터베이스의 테이블은 점으로 이어 적습니다.

| `TableName` | 읽는 테이블 |
|---|---|
| `sales.goods` | 스키마(MySQL은 데이터베이스, SQLite는 `ATTACH`한 이름) `sales`의 `goods` |
| `shop.dbo.goods`, `shop..goods` | SQL Server의 데이터베이스 `shop`에 있는 `goods` |
| `sales.[order details]`, `"my.shop"."Goods"` | 빈칸이나 점이 든 부분은 `"…"`, `[…]`, `` `…` ``로 묶습니다. 어느 데이터베이스에서나 셋 다 됩니다. |

이름에 점이 든 테이블(`sales.goods`라는 이름 하나)이 있으면 그것을 먼저 씁니다. 그래서 점을 쓰면 열 때 한 번 더 묻습니다. 부분을 모두 묶어 적으면 묻지 않고 나눈 대로 읽습니다.

## 다른 사람이 먼저 고친 행

읽은 뒤에 다른 사람이 고친 행을 덮어쓰지 않도록, 저장하기 전에 데이터베이스의 지금 값을 읽어 원래 값과 견줍니다. 다르면 어느 필드가 어떤 값으로 바뀌었는지 `EUpdateConflict`로 알리고 저장하지 않습니다. `TMemoryTable`의 `UpdateMode`가 무엇을 견줄지 정합니다.

| `UpdateMode` | 견주는 것 |
|---|---|
| `upWhereChanged` | 내가 고친 필드. `TMemoryTable`의 기본입니다. 다른 사람이 다른 필드를 고쳤으면 둘 다 남습니다. |
| `upWhereAll` | BLOB이 아닌 모든 필드. 지우는 행도 봅니다. |
| `upWhereKeyOnly` | 견주지 않습니다. 나중에 저장한 값이 남고, 다른 사람이 고친 것은 알 수 없습니다. `TQuery`와 `TTable`의 기본입니다. |

어느 것이든 행이 이미 지워졌으면 알립니다. 앞의 두 가지는 고친 행마다 한 번 더 조회합니다.

- 직접 쓴 `SQLUpdate`가 있으면 값을 견주지 않습니다. 문장의 조건에 `:OLD_필드이름`을 넣으십시오. 맞는 행이 없으면 충돌로 알립니다. 다만 MySQL은 같은 값으로 고친 행도 0행으로 세므로 알리지 않습니다.
- 서버의 트리거나 열의 자릿수가 저장한 값을 바꾸면 메모리에는 그 값이 없습니다. 같은 필드를 다시 고치기 전에 다시 읽으십시오. 그러지 않으면 충돌로 보입니다.

## 여러 테이블을 함께 저장하기

전표와 명세처럼 함께 저장해야 하는 것은 트랜잭션을 직접 엽니다. 저장한 행은 `Commit` 전에 변경 기록에서 빠지므로, 되돌릴 때 쓸 `Data`를 미리 받아 둡니다. `Data`에는 변경 기록도 들어 있습니다.

```pascal
var HeadBefore := HeadTable.Data;
var LineBefore := LineTable.Data;
MainDatabase.StartTransaction;
try
  HeadTable.ApplyUpdates;
  LineTable.ApplyUpdates;
  MainDatabase.Commit;
except
  if MainDatabase.InTransaction then
    MainDatabase.Rollback;
  HeadTable.Data := HeadBefore;
  LineTable.Data := LineBefore;
  raise;
end;
```

트랜잭션 안에서 `ApplyUpdates`가 실패하면 그 호출이 저장한 행만 되돌아가고 변경도 그대로 남습니다. 앞서 한 일은 트랜잭션에 남아 있으므로 오류를 고쳐 다시 부르거나 `Rollback`합니다. 오류로 서버가 트랜잭션을 끝낸 경우(교착, SQL Server의 `XACT_ABORT`)와 savepoint가 없는 ODBC 데이터베이스에서는 `Rollback`해야 합니다.

## 변경 보기와 되돌리기

| 이름 | 하는 일 |
|---|---|
| `ChangeCount` | 바뀐 행의 수 |
| `UpdateStatus` | 지금 행이 `usUnmodified`, `usModified`, `usInserted`, `usDeleted` 가운데 무엇인지 |
| `Field.OldValue` | 고치기 전의 값 |
| `StatusFilter := [usDeleted]` | 그 상태의 행만 보입니다. 지운 행도 볼 수 있습니다. `[]`이면 원래대로 돌아옵니다. |
| `RevertRecord` | 지금 행을 원래 값으로 |
| `UndoLastChange(True)` | 마지막 변경 하나를 되돌리고 그 행으로 갑니다. 되돌릴 것이 없으면 False |
| `SavePoint` | 값을 받아 두었다가 다시 넣으면 그때로 돌아갑니다. |
| `CancelUpdates` | 변경을 모두 버립니다. |
| `MergeChangeLog` | 지금 값을 원래 값으로 삼습니다. 직접 저장한 뒤에만 부릅니다. |

## 바뀐 것만 보내기

`Data`는 모든 행과 변경 기록, `Delta`는 바뀐 행만입니다. 둘 다 `OleVariant`이고 lumi 프로그램끼리 주고받습니다. 델파이의 `Data`와는 형식이 다릅니다.

```pascal
Received.Data := GoodsTable.Delta;            // 바뀐 행만 받습니다
Received.UpdateDataSet := GoodsQuery;
Received.ApplyUpdates;                        // 데이터베이스가 있는 쪽에서 저장합니다
```

웹 API로 보내거나 눈으로 볼 때는 JSON을 씁니다.

```pascal
Body := GoodsTable.DeltaToJSON;
Received.LoadFromJSONText(Body);
```

```json
{"schema": [{"name": "id", "type": "ftInteger", "size": 0}],
 "changes": [{"status": "modified", "before": {"id": 1}, "row": {"id": 7}},
             {"status": "deleted", "before": {"id": 2}}]}
```

파일로는 `SaveDeltaToFile`과 `SaveDeltaToJSON`으로 쓰고 `LoadFromFile`과 `LoadFromJSON`으로 읽습니다. 보낸 쪽에서는 저장됐다는 답을 받은 뒤 `MergeChangeLog`를 부릅니다. 먼저 부르면 실패했을 때 다시 보낼 것이 없습니다.

받은 변경을 다른 메모리 테이블에 적용하려면 `Target.ApplyDelta(Received)`를 부릅니다. `Target`에 `ixPrimary` 인덱스가 있어야 합니다.

받은 데이터셋에서 고친 행은 두 줄로 보입니다. 앞줄이 원래 행, 뒷줄이 고친 행입니다.

## 합계와 그룹

`Aggregates`에 식을 적으면 행이 바뀔 때마다 합계가 따라옵니다. 금액은 십진수로 더하고, NULL은 셈에서 뺍니다. 필터나 범위로 가려진 행도 빠집니다.

```pascal
var Total := SalesTable.Aggregates.Add;
Total.Expression := 'SUM(qty * price)';
SalesTable.AggregatesActive := True;
lblTotal.Caption := VarToStr(Total.Value);

SalesTable.AddIndex('byCustomer', 'customer;sale_date', [], '', '', 1);
SalesTable.IndexName := 'byCustomer';
var PerCustomer := SalesTable.Aggregates.Add;
PerCustomer.Expression := 'SUM(price)';
PerCustomer.IndexName := 'byCustomer';
PerCustomer.GroupingLevel := 1;               // 지금 행과 같은 고객의 합계
```

`GetGroupState(1)`은 지금 행이 그룹의 처음(`gbFirst`)인지 끝(`gbLast`)인지 알려 줍니다. 한 줄뿐인 그룹은 둘 다입니다.

## 같은 행을 두 가지로 보기

`CloneCursor`는 행을 복사하지 않고 함께 봅니다. 필터와 정렬, 지금 행은 따로입니다. 한쪽에서 고치면 다른 쪽에도 보입니다.

```pascal
UnpaidTable.CloneCursor(SalesTable, True);
UnpaidTable.Filter := 'paid = False';
UnpaidTable.Filtered := True;
```

## 델파이와 다른 점

- `FileName`, 델파이 XML 파일(`dfXML`)과 .cds 파일, `DataSetField`(중첩 데이터셋)는 없습니다. 파일은 `LoadFromFile`과 `SaveToFile`로 직접 읽고 씁니다.
- `fkInternalCalc` 필드는 행의 필드가 바뀌면 언제나 다시 셈합니다. 데이터베이스가 같은 이름의 열을 보내도 `OnCalcFields`의 값이 먼저입니다.
- `ProviderName`과 원격 서버 연결이 없습니다.
- `Aggregates`의 항목은 `Active`가 True로 시작합니다. `AggregatesActive`는 델파이처럼 False로 시작합니다.
- `DetailFields`를 비우면 `MasterFields`와 이름이 같은 필드로 잇고, 그런 필드가 없으면 지금 인덱스의 필드로 잇습니다.
- 글자 필드의 `SUM`과 `AVG`는 0이 아니라 NULL입니다.

## 물려받은 클래스에서 `Data.DB`를 쓸 때

`TMemoryTable`이나 `TQuery`를 물려받은 클래스의 메서드에서 `Data.DB.ftString`처럼 유닛 이름을 붙이면, 앞의 `Data`를 유닛이 아니라 `Data` 속성으로 읽습니다. `Data`는 `OleVariant`여서 컴파일은 되고, 실행할 때 `Invalid variant operation` 예외가 납니다. `uses`에 `Data.DB`를 두고 `ftString`이나 `TFieldType.ftString`으로 적으십시오.
