# Resource cleanup with autofree and defer

Register cleanup near the acquisition of each resource.

## Compare the two forms

### List lifetime

**Delphi-compatible syntax**

```pascal
L := TStringList.Create; try Use(L); finally L.Free; end;
```

**lumiPascal**

```pascal
var L := autofree TStringList.Create; Use(L);
```

Declare cleanup at acquisition. Lifetime extends to block exit.

### Deferred cleanup

**Delphi-compatible syntax**

```pascal
try Process; finally CloseFile(F); end;
```

**lumiPascal**

```pascal
defer CloseFile(F); Process;
```

Register after opening. Calls run in reverse order and read arguments at exit.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 91 tokens**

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

**lumiPascal · 66 tokens**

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

**What changes**　Register cleanup next to acquisition. Reverse execution order reads Count before freeing the list.

**Output**

```text
ready
2
done
```

Deferred expressions are evaluated when leaving the enclosing block. The most recent registration runs first. Count therefore prints 2 before done, then the list is freed. Insert Exit before the second Add and the output becomes 1 followed by done. Avoid automatic local cleanup for a button that must stay alive on its owner form.

[All lumiPascal topics](lumipascal.md)
