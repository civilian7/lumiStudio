# Objects as JSON

`System.ObjectJson` writes an object's published properties as JSON and sets the values of a JSON object into it. Settings files, saved layouts and a control's options handed to a script or an AI tool all follow the same rules.

```pascal
uses
  System.Json, System.ObjectJson;

var Json := TObjectJson.Save(Chart);              // only what differs from a new TChart
var Problems := TObjectJson.Apply(Chart, Json);   // only the keys the JSON has
var Schema := TObjectJson.Schema(Chart);          // the keys it takes and their kinds
```

The caller frees the `TJsonObject` that `Save` and `Schema` return.

## How values are written

The key is the property's name. Reading ignores case.

| Property type | JSON |
|---|---|
| integers, `Int64` | a number |
| `Single`, `Double`, `Currency` | a number that reads back as the same value |
| `Boolean` | `true`, `false` |
| strings, `Char` | a string |
| enumerations | `"sckCandle"`; `"candle"`, without the prefix, is read too |
| sets | `["fsBold","fsItalic"]`; the older `"[fsBold,fsItalic]"` is read too |
| `TDateTime`, `TDate`, `TTime` | `"2026-12-25T09:30:00"`, `"2026-12-25"`, `"09:30:00"` |
| a nested object (`TFont`) | an object |
| `TStrings` | an array of strings; one string is read as its `Text` |
| a combo box's `Items` | an array of strings; with values other than the names, or icons, an array of objects like a list box's items: `[{"Caption":"A","Value":"1"}]`. Both are read, and an item without `Value` has its name as the value |
| `TCollection` | an array of objects; the array replaces every item |
| another component | its `Name`; `null` is `nil` |
| `TColor` | `"#RRGGBB"`; a system color by its name, `"clBtnFace"` |

Events are not written. Neither are record, array, `Variant` and interface properties; the schema lists them as `"kind": "other"`.

Dates and times are local time, to the millisecond. A trailing `Z` or `+09:00` is converted to local time when read.

A color is read from `#RGB`, `#RRGGBB`, `#AARRGGBB`, an identifier such as `clRed`, a CSS color such as `red` or `rgb(64 128 192)`, or a number. The color conversion is registered in every program that uses `Vcl.Graphics`.

A collection's items are always made from the collection's `ItemClass`. No object is ever made from a class name in the JSON.

A component reference is looked for under the same `Owner` only. A property that points at a component of another form or data module is not written.

## Options for saving

```pascal
TObjectJson.Save(Edit1);                                  // [ojSkipDefaults]
TObjectJson.Save(Edit1, []);                              // every property
TObjectJson.Save(Edit1, [ojSkipDefaults, ojSkipLayout]);  // without place and size
```

- `ojSkipDefaults` leaves out the properties whose value is that of a new object of the same class, and those declared `stored False`. A nested object with nothing but defaults is left out as a whole. The new object to compare with is made only for components and collection items; for any other object the property's declared `default` decides.
- `ojSkipLayout` leaves out a component's `Left`, `Top`, `Width`, `Height`, `Align`, `AlignWithMargins`, `Anchors`, `Margins`, `Constraints` and `TabOrder`. `TObjectJson.RegisterLayoutProperty` adds a name.
- `ojIncludeSecrets` writes and reads `[Secret]` properties too.

A component's `Name` is never written.

## Applying, and the problems

`Apply` sets only the keys the JSON has, in their order. When one fails it goes on with the rest and returns what failed. Nothing that was set is taken back.

```pascal
for var Problem in TObjectJson.Apply(Chart, Json) do
  Log.Warn($'{Problem.Path}: {Problem.Text}');
```

| `Code` | Meaning |
|---|---|
| `unknownKey` | There is no such key. `Expected` holds the nearest key when one is near. |
| `badValue` | The value is of the wrong kind. `Expected` says what is taken (`one of sckCandle, sckBar`, `a number`). |
| `readOnly` | The property is read-only. |
| `setterError` | The property refused the value. `Text` is the exception's message. |
| `noComponent` | No component of that name under the same `Owner`. |
| `tooDeep` | Objects are nested more than 32 deep. |

`Path` is where it happened, such as `Axes[1].Min`.

A value that did not go in because of the order of the keys, such as `Position` written before `Max`, and a value that a later key changed, are set once more after the others. If the property still raises, that is a `setterError`.

Keys that begin with `$` (`$version`) are passed over.

`ojCheckOnly` sets nothing and only reports. Whether a property refuses a value is known only by setting it, so no `setterError` is reported.

```pascal
var Problems := TObjectJson.Apply(Chart, Json, [ojCheckOnly]);
```

Applying to a control (a descendant of `TCustomControl`) is wrapped in `BeginUpdate` and `EndUpdate`, so it is painted once. `TObjectJson.RegisterUpdateScope` does the same for another class.

## Attributes

```pascal
type
  TServerOptions = class(TPersistent)
  published
    [Persistent('server_url')]   // another key
    property Url: string read FUrl write FUrl;
    [Transient]                  // never written or read
    property LastError: string read FLastError write FLastError;
    [Secret]                     // only with ojIncludeSecrets
    property Token: string read FToken write FToken;
  end;
```

They are the attributes of `System.Settings`. `Application.LoadSettings` and `Application.Config.ReadObject` read and write their values through this unit.

## Reading an old key

When a property was renamed, or was saved under another key before, register the old key. It is only read; writing uses the new key.

```pascal
TObjectJson.RegisterAlias(TMyChart, 'log', 'LogScale');
```

## Keys that are not published properties

An object that writes more than its properties implements `IJsonExtras`. `Save` calls `SaveJsonExtras` after the properties, `Apply` calls `ApplyJsonExtras` after them.

```pascal
type
  TMyChart = class(TCustomControl, IJsonExtras)
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);
  end;

procedure TMyChart.ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
  var AHandledKeys: TArray<string>);
begin
  if not AJson.Contains('indicators') then
    Exit;
  AHandledKeys := AHandledKeys + ['indicators'];
  if ojCheckOnly in AOptions then
    Exit;
  LoadIndicators(AJson.A['indicators']);
end;
```

A key added to `AHandledKeys` is not reported as `unknownKey`. The `Path` of a problem added to `AProblems` starts at the object. With `ojCheckOnly` in the options, change nothing and only add problems.

## The schema

`TObjectJson.Schema(AClass)` and `TObjectJson.Schema(AObject)` return the keys as JSON. From an object the keys of its nested objects and of its collections' items are included.

```json
{
  "class": "TSeriesOptions",
  "properties": {
    "Kind": { "kind": "enum", "values": ["sckCandle", "sckBar"], "default": "sckCandle" },
    "LineWidth": { "kind": "integer", "default": 1 },
    "Color": { "kind": "color" },
    "Font": { "kind": "object", "class": "TFont", "properties": { "Size": { "kind": "integer" } } },
    "Lines": { "kind": "strings", "class": "TStrings" },
    "Axes": { "kind": "collection", "class": "TAxes", "itemClass": "TAxis", "item": { "class": "TAxis", "properties": {} } },
    "Total": { "kind": "number", "readOnly": true }
  },
  "extras": true
}
```

`kind` is one of `integer`, `number`, `boolean`, `string`, `char`, `enum`, `set`, `dateTime`, `date`, `time`, `object`, `strings`, `collection`, `component`, `other`, or the name of a registered type (`color`). `aliases` are old keys, `layout` marks a layout property, `secret` a `[Secret]` one, and `extras` an object that implements `IJsonExtras`.

## Registering a type

A type this unit does not know is registered with a descendant of `TJsonTypeConverter`. `TColor` is registered this way (`Vcl.ObjectJsonTypes`).

```pascal
TObjectJson.RegisterType(TypeInfo(TPercent), PercentConverter);
```

Whoever registers a converter owns it, and frees it after `UnregisterType`. A package that is unloaded while the program runs takes back what it registered, with `UnregisterType` and `TObjectJson.Unregister(AClass)`, before it goes.
