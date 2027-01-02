# Enumerations and set operations

Represent permissions as a set. Test a single permission separately from the requirement that a user hold every permission in a group.

## Set operations

| Syntax | Meaning |
|---|---|
| `CanEdit in User` | Tests membership of one permission. |
| `Required <= User` | Tests whether every required permission is present. Extra permissions are allowed. |
| `A + B, A * B, A - B` | Return the union, intersection and difference. A is unchanged until you assign the result. |
| `Include(User, CanEdit)` | Adds a permission in place. `Exclude` removes it. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

```pascal
program Rights;
type
  TRight = (CanRead, CanEdit, CanPrint);
  TRights = set of TRight;
var
  User, Required: TRights;
begin
  User := [CanRead, CanPrint];
  Required := [CanRead, CanEdit];
  WriteLn(Ord(Required <= User));
  Include(User, CanEdit);
  WriteLn(Ord(Required <= User));
  User := User - [CanPrint];
  WriteLn(Ord(CanPrint in User));
end.
```

**Output**

```text
0
1
0
```

## Sets and arrays

`CanEdit` is initially missing, so the first result is 0. After adding it, the subset test succeeds even with the extra print permission. Removing print access leaves the required permissions intact.

Replace `Required <= User` with `Required = User`. The second result becomes 0 because equality requires identical members. The empty set [] is a subset of every set.

Sets preserve neither order nor duplicates. Use an array or dictionary when counts matter. If you persist ordinal values, review existing data before reordering an enumeration.

**Related topics**　[Static arrays, dynamic arrays and copying](pascal-arrays.md) · [lumiPascal contents](lumipascal.md)
