# SQLite 조회와 그리드 연결하기

메모리 안에 상품 두 건을 만들고 상품 번호순으로 읽습니다. 실습 연결이 닫히면 데이터는 사라집니다. 실제 업무 데이터베이스의 연결 정보는 사용하지 마세요.

## 콘솔에서 조회 결과 확인하기

**파일 > 새로 만들기 > 콘솔 애플리케이션**에서 `GoodsDemo`를 만듭니다. 새 프로젝트의 **프로젝트 > 소스 보기**에서 프로그램 전체를 아래 코드로 바꾸고 저장합니다.

```pascal
program GoodsDemo;
uses System.SysUtils, Data.DB, Data.Sql.Components;

procedure ListGoods;
begin
  var Db := autofree TDatabase.Create(nil);
  Db.Driver := dbSQLite;
  Db.DatabaseName := ':memory:';
  Db.Pooling.Enabled := False;
  Db.Connected := True;
  Db.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
  Db.Connection.Execute('INSERT INTO goods VALUES (1, ''Pen''), (2, ''Book'')');
  var Q := autofree TQuery.Create(nil);
  Q.Database := Db;
  Q.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  Q.Open;
  while not Q.Eof do
  begin
    WriteLn(Q.FieldByName('name').AsString);
    Q.Next;
  end;
end;

begin
  ListGoods;
end.
```

**Ctrl+Shift+F9**로 실행하면 `Pen`, `Book` 순서로 출력됩니다. 콘솔이 바로 닫히면 프로젝트 폴더에서 PowerShell로 `lumi run .`을 실행합니다. SELECT의 `ORDER BY id`를 `ORDER BY name`으로 바꾸면 Book이 먼저 나옵니다. 반복문에서 Next를 빼면 같은 행을 계속 읽게 됩니다.

## 폼에서 같은 데이터를 표시하려면

콘솔의 지역 변수는 루틴이 끝나면 해제됩니다. 폼에서는 폼과 함께 유지되는 컴포넌트를 사용합니다. 새 VCL 폼에 TDatabase, TQuery, TDataSource, TDBGrid, TButton을 놓고 Name을 각각 `StoreDb`, `Goods`, `RowsSource`, `GoodsGrid`, `LoadButton`으로 지정합니다. LoadButton의 Caption은 `Load`로 바꿉니다.

1. 객체 인스펙터에서 Goods.Database를 StoreDb로 지정합니다.
2. RowsSource.DataSet을 Goods로 지정합니다.
3. GoodsGrid.DataSource를 RowsSource로 지정합니다.
4. 유닛의 uses에 Data.Sql.Components가 있는지 확인합니다. 버튼을 두 번 클릭하고 이벤트 본문에 아래 코드를 넣습니다.

```pascal
  if not StoreDb.Connected then
  begin
    StoreDb.Driver := dbSQLite;
    StoreDb.DatabaseName := ':memory:';
    StoreDb.Pooling.Enabled := False;
    StoreDb.Connected := True;
    StoreDb.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
    StoreDb.Connection.Execute('INSERT INTO goods VALUES (1, ''Pen''), (2, ''Book'')');
  end;
  Goods.Close;
  Goods.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  Goods.Open;
```

실행 후 버튼을 누르면 두 행이 나타납니다. 다시 누르면 기존 연결에서 조회만 반복합니다. 빈 그리드가 보이면 먼저 쿼리가 열렸는지, 그다음 DataSet과 DataSource가 순서대로 연결됐는지 확인합니다. 편집 내용을 저장하려면 [메모리 테이블과 변경 저장](memory-tables.md)을 참고하세요.

[![Load 버튼으로 조회한 결과입니다. id 순서로 Pen과 Book이 한 행씩 표시됩니다.](assets/goods.png)](assets/goods.png)

*Load 버튼으로 조회한 결과입니다. id 순서로 Pen과 Book이 한 행씩 표시됩니다.*

## SQL 실행과 결과 읽기

콘솔 예제에서 `Q.Database := Db;` 다음의 `Q.SQL.Text`와 `Q.Open;` 두 줄을 아래 코드로 교체하세요. 기존 `while` 루프는 그대로 둡니다.

```pascal
  var Changed := Db.ExecSQL(
    'UPDATE goods SET name = :name WHERE id = :id', ['Pencil', 1]);
  WriteLn(Changed);
  var Total: Integer := Db.ExecSQLScalar('SELECT COUNT(*) FROM goods');
  WriteLn(Total);
  Q.ExecSQL('UPDATE goods SET name = :name WHERE id = :id', ['Notebook', 2]);
  Q.Open('SELECT id, name FROM goods WHERE id >= :id ORDER BY id', [1]);
```

첫 줄에는 변경된 행 수 `1`, 둘째 줄에는 전체 행 수 `2`가 표시됩니다. 이어서 `Pencil`과 `Notebook`이 출력됩니다.

- **TDatabase.ExecSQL**은 SQL을 실행하고 변경된 행 수를 반환합니다. **TDatabase.ExecSQLScalar**는 첫 행의 첫 열을 `Variant`로 반환합니다. 결과 행이 없으면 `Unassigned`(`VarIsEmpty`), 열 값이 SQL의 `NULL`이면 `Null`(`VarIsNull`)입니다.
- **TQuery.ExecSQL(SQL)**은 쿼리의 SQL을 교체하고 실행한 뒤 `RowsAffected`를 반환합니다. **TQuery.Open(SQL)**은 기존 결과를 닫고 새 조회 결과를 엽니다.
- 네 메서드 모두 SQL 뒤에 매개변수 값 배열을 전달할 수 있습니다. 이름이 처음 등장한 순서대로 값을 지정합니다. 같은 이름이 반복되면 값은 한 번만 전달합니다. 이름 수와 값 수가 다르면 `EDatabaseError`가 발생합니다.

## 그리드의 포커스와 편집 제한

폼 예제의 `Goods.Open;` 다음에 아래 코드를 추가하세요.

```pascal
GoodsGrid.ReadOnly := True;
GoodsGrid.SelectedField := Goods.FieldByName('name');
if GoodsGrid.SelectedField <> nil then
  Caption := GoodsGrid.SelectedField.FieldName;
```

`TDBGrid.SelectedField`에 필드를 대입하면 현재 행에서 해당 열로 포커스가 이동합니다. 그 필드를 표시하는 열이 없으면 포커스가 유지됩니다. 포커스가 있는 셀이 없거나 열에 필드가 연결되지 않았다면 `nil`을 반환합니다.

`TDBGrid.ReadOnly`를 `True`로 설정하면 그리드에서 셀을 편집할 수 없습니다. 폼 파일에는 `Options`의 `goReadOnly`로 저장됩니다.
