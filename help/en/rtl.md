# RTL types and functions

## System.SysUtils

TryStrToInt(Text, N) returns a Boolean. Use N only on success and check range separately. StrToInt raises EConvertError on failure. IntToStr returns plain digits with a sign if needed. ExtractFileExt('bill.pdf') returns '.pdf'. See [conversion errors](pascal-failures.md).

## Collections

Use System.Classes for TStringList and System.Generics.Collections for TList<T> and TDictionary<K,V>. A two-item list has Count 2 and last index 1. Clear removes the entries. Avoid returning an object freed at local scope exit. See [cleanup](pascal-cleanup.md).

## Data

See [decimal arithmetic](platform-reference.md#decimal-numbers), [object serialization](object-json.md) and [data sets](memory-tables.md).

[RTL/VCL Reference](rtl-vcl.md)
