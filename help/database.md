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
