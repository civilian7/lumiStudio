# autofree와 defer로 자원 정리하기

파일이나 목록을 사용한 뒤 정리할 코드를 자원을 얻는 위치에 적어 두면 중간에 루틴을 빠져나가도 정리 순서를 추적하기 쉽습니다.

## 기존 문법과 비교

### 목록 수명

**델파이 호환 문법**

```pascal
L := TStringList.Create; try Use(L); finally L.Free; end;
```

**lumiPascal**

```pascal
var L := autofree TStringList.Create; Use(L);
```

획득 위치에 해제 방식을 명시합니다. 수명은 둘러싼 블록 끝까지입니다.

### 나중에 정리

**델파이 호환 문법**

```pascal
try Process; finally CloseFile(F); end;
```

**lumiPascal**

```pascal
defer CloseFile(F); Process;
```

정리할 동작을 파일을 연 직후 등록합니다. 여러 개면 역순이고 인수는 종료할 때 읽습니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 91토큰**

```pascal
program Cleanup;
uses System.Classes;

procedure Collect;
var
  Names: TStringList;
begin
  Names := TStringList.Create;
  try
    Names.Add('Mina');
    Names.Add('Jin');
    WriteLn('ready');
  finally
    try
      WriteLn(Names.Count);
      WriteLn('done');
    finally
      Names.Free;
    end;
  end;
end;

begin
  Collect;
end.
```

**lumiPascal · 66토큰**

```pascal
program Cleanup;
uses System.Classes;

procedure Collect;
begin
  var Names := autofree TStringList.Create;
  defer WriteLn('done');
  defer WriteLn(Names.Count);
  Names.Add('Mina');
  Names.Add('Jin');
  WriteLn('ready');
end;

begin
  Collect;
end.
```

**비교 포인트**　정리할 작업을 리소스 생성 직후 등록합니다. 등록 순서의 역순으로 실행되므로 목록을 해제하기 전에 Count를 읽습니다.

**실행 결과**

```text
ready
2
done
```

## 등록할 때와 실행할 때

처음 등록하는 시점에 Names.Count는 0입니다. **defer는 블록을 떠날 때 식을 계산**하므로 실제 출력은 2입니다. 나중에 등록한 작업이 먼저 실행됩니다.

1. 일반 문장인 WriteLn이 ready를 출력합니다.
2. 마지막 defer가 현재 목록 길이 2를 읽습니다.
3. 먼저 등록한 defer가 done을 출력합니다.
4. 처음 선언한 autofree 변수가 목록을 해제합니다.

두 번째 Add 앞에 Exit를 넣으면 ready는 사라지고 1과 done만 나옵니다. 정리할 작업이 여러 개면 서로 의존하는 자원이 먼저 해제되지 않도록 등록 순서를 확인합니다.

**폼이 소유하는 객체**는 폼이 해제할 때까지 필요할 수 있습니다. 버튼을 폼에 붙여 계속 쓸 때는 블록 끝에서 자동 해제하도록 선언하지 마세요. 호출자에게 반환할 객체도 누가 해제할지 먼저 정합니다.

[lumiPascal 전체 목차](lumipascal.md)
