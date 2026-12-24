unit Reporting.Model;

{ A report's template: its paper, styles, parameters, bands and the items on them. The published properties are the one
  source of the file (camelCase JSON, a default not written), of the designer's inspector and of the check: a property
  added here is in all three. Lengths are millimetres, type sizes points, colours #RRGGBB (or #RRGGBBAA). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Reporting.Data;
{$ENDREGION}

const
  ReportFileExtension = '.lumireport';
  ReportFormatVersion = 1;

type
  EReportTemplate = class(Exception);

  TReportIssue = record
    { bands[2].items[0].text }
    Place: string;
    Text: string;
    IsWarning: Boolean;
    function ToString: string;
  end;

  TReportIssues = class(TList<TReportIssue>)
  public
    procedure Report(const APlace, AText: string; AWarning: Boolean = False);
    function HasErrors: Boolean;
    function ToText: string;
  end;

  TReportHorzAlign = (haLeft, haCenter, haRight, haJustify);
  TReportVertAlign = (vaTop, vaMiddle, vaBottom);
  { wrWord keeps a Korean word whole, wrLetter breaks between its syllables as a browser does }
  TReportWrap = (wrWord, wrLetter, wrNone);
  TReportLineStyle = (lsSolid, lsDash, lsDot);
  TReportSide = (rsLeft, rsTop, rsRight, rsBottom);
  TReportSides = set of TReportSide;
  TReportShape = (rshRectangle, rshRoundRect, rshEllipse);
  TReportImageFit = (ifContain, ifStretch, ifCenter);
  TReportTotalKind = (tkSum, tkAvg, tkMin, tkMax, tkCount);
  TReportBandKind = (rbTitle, rbPageHeader, rbPageFooter, rbData, rbDataHeader, rbDataFooter, rbGroupHeader,
    rbGroupFooter, rbSummary, rbBackground);

  { What a template is made of: streamed by its published properties }
  TReportElement = class(TPersistent)
  private
    FName: string;
  public
    constructor Create; virtual;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); virtual;
    procedure SaveToJson(AObject: TJsonObject); virtual;
    procedure Assign(ASource: TPersistent); override;
  published
    property Name: string read FName write FName;
  end;

  TReportElementClass = class of TReportElement;

  { The look of a text: an item's own, or a named style that items share }
  TReportStyle = class(TReportElement)
  private
    FFontName: string;
    FFontSize: Double;
    FBold: Boolean;
    FItalic: Boolean;
    FUnderline: Boolean;
    FStrikeout: Boolean;
    FColor: string;
    FFill: string;
    FFrame: TReportSides;
    FFrameColor: string;
    FFrameWidth: Double;
    FFrameStyle: TReportLineStyle;
  public
    constructor Create; override;
  published
    { empty and 0: the document's }
    property FontName: string read FFontName write FFontName;
    property FontSize: Double read FFontSize write FFontSize;
    property Bold: Boolean read FBold write FBold default False;
    property Italic: Boolean read FItalic write FItalic default False;
    property Underline: Boolean read FUnderline write FUnderline default False;
    property Strikeout: Boolean read FStrikeout write FStrikeout default False;
    { empty: black }
    property Color: string read FColor write FColor;
    { empty: none }
    property Fill: string read FFill write FFill;
    property Frame: TReportSides read FFrame write FFrame default [];
    property FrameColor: string read FFrameColor write FFrameColor;
    property FrameWidth: Double read FFrameWidth write FFrameWidth;
    property FrameStyle: TReportLineStyle read FFrameStyle write FFrameStyle default lsSolid;
  end;

  TReportParam = class(TReportElement)
  private
    FCaption: string;
    FValue: string;
  published
    property Caption: string read FCaption write FCaption;
    { the value when the application gives none: a number and an ISO date are those, the rest text }
    property Value: string read FValue write FValue;
  end;

  TReportItem = class(TReportStyle)
  private
    FLeft: Double;
    FTop: Double;
    FWidth: Double;
    FHeight: Double;
    FVisibleIf: string;
    FStretch: Boolean;
  public
    constructor Create; override;
    class function TypeName: string; virtual; abstract;
    procedure SaveToJson(AObject: TJsonObject); override;
  published
    property Left: Double read FLeft write FLeft;
    property Top: Double read FTop write FTop;
    property Width: Double read FWidth write FWidth;
    property Height: Double read FHeight write FHeight;
    property VisibleIf: string read FVisibleIf write FVisibleIf;
    { to the bottom of the band as printed: a table's cells beside one that grew }
    property Stretch: Boolean read FStretch write FStretch default False;
  end;

  TReportItemClass = class of TReportItem;

  TReportTextItem = class(TReportItem)
  private
    FText: string;
    FStyle: string;
    FFormat: string;
    FHorzAlign: TReportHorzAlign;
    FVertAlign: TReportVertAlign;
    FWrap: TReportWrap;
    FPadding: Double;
    FLineSpacing: Double;
    FAngle: Double;
    FCanGrow: Boolean;
    FCanShrink: Boolean;
    FHideRepeated: Boolean;
    FHideZero: Boolean;
    FConditions: TStrings;
    procedure SetConditions(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
  published
    { with [expression] or [expression|format] in it }
    property Text: string read FText write FText;
    property Style: string read FStyle write FStyle;
    property Format: string read FFormat write FFormat;
    property HorzAlign: TReportHorzAlign read FHorzAlign write FHorzAlign default haLeft;
    property VertAlign: TReportVertAlign read FVertAlign write FVertAlign default vaTop;
    property Wrap: TReportWrap read FWrap write FWrap default wrWord;
    property Padding: Double read FPadding write FPadding;
    { times the font's own line }
    property LineSpacing: Double read FLineSpacing write FLineSpacing;
    { degrees, clockwise }
    property Angle: Double read FAngle write FAngle;
    property CanGrow: Boolean read FCanGrow write FCanGrow default False;
    property CanShrink: Boolean read FCanShrink write FCanShrink default False;
    { blank when the row before on the page printed the same }
    property HideRepeated: Boolean read FHideRepeated write FHideRepeated default False;
    property HideZero: Boolean read FHideZero write FHideZero default False;
    { a line each: Amount < 0 => color:#C00000; bold:true }
    property Conditions: TStrings read FConditions write SetConditions;
  end;

  { From the corner Left, Top to the opposite one; Descending False: from the bottom left up }
  TReportLineItem = class(TReportItem)
  private
    FDescending: Boolean;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Descending: Boolean read FDescending write FDescending default True;
  end;

  TReportShapeItem = class(TReportItem)
  private
    FShape: TReportShape;
    FRadius: Double;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Shape: TReportShape read FShape write FShape default rshRectangle;
    property Radius: Double read FRadius write FRadius;
  end;

  TReportImageItem = class(TReportItem)
  private
    FValue: string;
    FData: string;
    FFileName: string;
    FFit: TReportImageFit;
  public
    class function TypeName: string; override;
  published
    { an expression: a blob field, or base64 text }
    property Value: string read FValue write FValue;
    { the picture itself, base64 }
    property Data: string read FData write FData;
    { beside the template, when it is a file }
    property FileName: string read FFileName write FFileName;
    property Fit: TReportImageFit read FFit write FFit default ifContain;
  end;

  TReportBarcodeItem = class(TReportItem)
  private
    FText: string;
    FSymbology: string;
    FShowText: Boolean;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Text: string read FText write FText;
    { code128, ean13, qrcode ...: the platform's barcode names, lower case (TBarcodeSymbology without bcs) }
    property Symbology: string read FSymbology write FSymbology;
    property ShowText: Boolean read FShowText write FShowText default True;
  end;

  TReportCheckItem = class(TReportItem)
  private
    FValue: string;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Value: string read FValue write FValue;
  end;

  { Rows by columns with a total in each cell }
  TReportCrossTabItem = class(TReportItem)
  private
    FTable: string;
    FRowFields: TStrings;
    FColumnFields: TStrings;
    FValue: string;
    FTotal: TReportTotalKind;
    FFormat: string;
    FFilter: string;
    FRowHeaderWidth: Double;
    FCellWidth: Double;
    FRowHeight: Double;
    FHeaderFill: string;
    FRowTotals: Boolean;
    FColumnTotals: Boolean;
    FTotalCaption: string;
    FSorted: Boolean;
    procedure SetRowFields(AValue: TStrings);
    procedure SetColumnFields(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
  published
    property Table: string read FTable write FTable;
    property Filter: string read FFilter write FFilter;
    { an expression a line }
    property RowFields: TStrings read FRowFields write SetRowFields;
    property ColumnFields: TStrings read FColumnFields write SetColumnFields;
    property Value: string read FValue write FValue;
    property Total: TReportTotalKind read FTotal write FTotal default tkSum;
    property Format: string read FFormat write FFormat;
    property RowHeaderWidth: Double read FRowHeaderWidth write FRowHeaderWidth;
    property CellWidth: Double read FCellWidth write FCellWidth;
    property RowHeight: Double read FRowHeight write FRowHeight;
    property HeaderFill: string read FHeaderFill write FHeaderFill;
    { the column of the rows' totals, the row of the columns' }
    property RowTotals: Boolean read FRowTotals write FRowTotals default True;
    property ColumnTotals: Boolean read FColumnTotals write FColumnTotals default True;
    property TotalCaption: string read FTotalCaption write FTotalCaption;
    { False: in the order the rows bring them }
    property Sorted: Boolean read FSorted write FSorted default True;
  end;

  TReportBand = class(TReportElement)
  private
    FKind: TReportBandKind;
    FHeight: Double;
    FTable: string;
    FLink: string;
    FFilter: string;
    FSort: string;
    FExpression: string;
    FGroup: string;
    FVisibleIf: string;
    FFill: string;
    FAlternateFill: string;
    FNewPage: Boolean;
    FKeepTogether: Boolean;
    FRepeatOnPage: Boolean;
    FCanShrink: Boolean;
    FCanSplit: Boolean;
    FFillPage: Boolean;
    FMinRows: Integer;
    FPrintIfEmpty: Boolean;
    FColumnCount: Integer;
    FColumnGap: Double;
    FItems: TObjectList<TReportItem>;
    FBands: TObjectList<TReportBand>;
    FParent: TReportBand;
    function IsRepeatStored: Boolean;
    procedure SetKind(AValue: TReportBandKind);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    procedure Assign(ASource: TPersistent); override;
    function AddBand(AKind: TReportBandKind): TReportBand;
    function AddItem(AClass: TReportItemClass): TReportItem;
    { the first band of the kind right inside; nil }
    function ChildOf(AKind: TReportBandKind): TReportBand;
    property Kind: TReportBandKind read FKind write SetKind;
    property Items: TObjectList<TReportItem> read FItems;
    { inside a data band: its headers, footers, groups and the data bands of the rows below each row }
    property Bands: TObjectList<TReportBand> read FBands;
    property Parent: TReportBand read FParent;
  published
    property Height: Double read FHeight write FHeight;
    { a data band's rows }
    property Table: string read FTable write FTable;
    { "OrderNo=No": this table's column = one of the row above; more with commas. Nested JSON needs none }
    property Link: string read FLink write FLink;
    property Filter: string read FFilter write FFilter;
    { "Dept, Amount desc" }
    property Sort: string read FSort write FSort;
    { a group header's: a new group where its value changes }
    property Expression: string read FExpression write FExpression;
    { a group footer's: the name of its header; empty: the nearest without a footer }
    property Group: string read FGroup write FGroup;
    property VisibleIf: string read FVisibleIf write FVisibleIf;
    property Fill: string read FFill write FFill;
    { every other row's }
    property AlternateFill: string read FAlternateFill write FAlternateFill;
    property NewPage: Boolean read FNewPage write FNewPage default False;
    { a group header's: the whole group on one page, if a page can hold it }
    property KeepTogether: Boolean read FKeepTogether write FKeepTogether default False;
    { again at the top of each page the rows go on to }
    property RepeatOnPage: Boolean read FRepeatOnPage write FRepeatOnPage stored IsRepeatStored;
    property CanShrink: Boolean read FCanShrink write FCanShrink default False;
    { over two pages even when the next one could hold it whole }
    property CanSplit: Boolean read FCanSplit write FCanSplit default False;
    { empty rows to the bottom of the last page: a form's ruled lines }
    property FillPage: Boolean read FFillPage write FFillPage default False;
    { empty rows up to this many }
    property MinRows: Integer read FMinRows write FMinRows default 0;
    property PrintIfEmpty: Boolean read FPrintIfEmpty write FPrintIfEmpty default False;
    { labels: this many beside each other }
    property ColumnCount: Integer read FColumnCount write FColumnCount default 1;
    property ColumnGap: Double read FColumnGap write FColumnGap;
  end;

  TReportDocument = class(TReportElement)
  private
    FTitle: string;
    FPaper: string;
    FPaperWidth: Double;
    FPaperHeight: Double;
    FLandscape: Boolean;
    FMarginLeft: Double;
    FMarginTop: Double;
    FMarginRight: Double;
    FMarginBottom: Double;
    FFontName: string;
    FFontSize: Double;
    FWatermark: string;
    FStyles: TObjectList<TReportStyle>;
    FParameters: TObjectList<TReportParam>;
    FBands: TObjectList<TReportBand>;
    FSampleData: TJsonObject;
    FBaseFolder: string;
    procedure CheckBands(ABands: TObjectList<TReportBand>; const APlace: string; AData: TReportData;
      AIssues: TReportIssues);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Clear;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    { a template with errors raises EReportTemplate and names them, unless AIssues takes them }
    procedure LoadFromText(const AText: string; AIssues: TReportIssues = nil);
    procedure LoadFromFile(const AFileName: string; AIssues: TReportIssues = nil);
    function ToText: string;
    procedure SaveToFile(const AFileName: string);
    { names, expressions, styles, places on the paper. With data, the fields too }
    procedure Validate(AIssues: TReportIssues; AData: TReportData = nil);
    { the paper as it lies, millimetres }
    procedure GetPageSize(out AWidth, AHeight: Double);
    function ContentWidth: Double;
    function FindStyle(const AStyleName: string): TReportStyle;
    function AddBand(AKind: TReportBandKind): TReportBand;
    { a name no element has yet: text1, text2 ... }
    function UniqueName(const APrefix: string): string;
    procedure VisitBands(const AVisit: TProc<TReportBand>);
    property Styles: TObjectList<TReportStyle> read FStyles;
    property Parameters: TObjectList<TReportParam> read FParameters;
    property Bands: TObjectList<TReportBand> read FBands;
    { "sampleData" in the file: what the designer and a check show without the application's; nil: none }
    property SampleData: TJsonObject read FSampleData;
    procedure SetSampleData(const AText: string);
    { where an image's file name starts }
    property BaseFolder: string read FBaseFolder write FBaseFolder;
  published
    property Title: string read FTitle write FTitle;
    { A3 A4 A5 B4 B5 Letter Legal, or custom with the two below }
    property Paper: string read FPaper write FPaper;
    property PaperWidth: Double read FPaperWidth write FPaperWidth;
    property PaperHeight: Double read FPaperHeight write FPaperHeight;
    property Landscape: Boolean read FLandscape write FLandscape default False;
    property MarginLeft: Double read FMarginLeft write FMarginLeft;
    property MarginTop: Double read FMarginTop write FMarginTop;
    property MarginRight: Double read FMarginRight write FMarginRight;
    property MarginBottom: Double read FMarginBottom write FMarginBottom;
    property FontName: string read FFontName write FFontName;
    property FontSize: Double read FFontSize write FFontSize;
    property Watermark: string read FWatermark write FWatermark;
  end;

  { the page as printed: $AARRGGBB }
  TReportColor = Cardinal;

const
  ReportItemClasses: array[0..6] of TReportItemClass = (TReportTextItem, TReportLineItem, TReportShapeItem,
    TReportImageItem, TReportBarcodeItem, TReportCheckItem, TReportCrossTabItem);
  ReportPaperNames: array[0..6] of string = ('A3', 'A4', 'A5', 'B4', 'B5', 'Letter', 'Legal');
  { names every expression knows }
  ReportSystemNames: array[0..7] of string = ('Page', 'TotalPages', 'Row', 'GroupRow', 'RowCount', 'Now', 'Today',
    'ReportTitle');

function BandKindName(AKind: TReportBandKind): string;
{ False: not a colour. An empty text gives ADefault }
function TryReportColor(const AText: string; ADefault: TReportColor; out AColor: TReportColor): Boolean;
function ReportColorOf(const AText: string; ADefault: TReportColor): TReportColor;
{ "Amount < 0 => color:#C00000; bold:true" applied over a style; the condition's part alone }
function SplitReportCondition(const ALine: string; out ACondition: string; AStyle: TReportStyle): Boolean;
{ the text of a parameter's default as a value }
function ReportParameterValue(const AText: string): Variant;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.TypInfo,
  System.Variants,
  System.Math,
  System.IOUtils,
  Reporting.Expressions;
{$ENDREGION}

resourcestring
  SReportUnknownProperty = '모르는 속성입니다';
  SReportBadValue = '값이 맞지 않습니다: %s';
  SReportUnknownType = '모르는 종류입니다: %s';
  SReportNotTemplate = '리포트 템플릿이 아닙니다 ("report": 1 이 없습니다)';
  SReportNewer = '더 새로운 판의 템플릿입니다: %d';
  SReportUnknownPaper = '모르는 용지입니다: %s';
  SReportUnknownStyle = '모르는 스타일입니다: %s';
  SReportUnknownTable = '데이터에 없는 표입니다: %s';
  SReportUnknownField = '데이터에 없는 이름입니다: %s';
  SReportNoTable = 'data 밴드에 table 이 없습니다';
  SReportNoExpression = 'groupHeader 밴드에 expression 이 없습니다';
  SReportNoGroup = '짝이 되는 groupHeader 가 없습니다';
  SReportBandPlace = '%s 밴드는 이 자리에 둘 수 없습니다';
  SReportDuplicate = '이름이 겹칩니다: %s';
  SReportOutside = '용지의 인쇄 영역을 벗어납니다';
  SReportBadColor = '색이 아닙니다: %s';
  SReportBadCondition = '"조건 => 속성:값" 모양이 아닙니다: %s';
  SReportBadLink = '"열=위 행의 열" 모양이 아닙니다: %s';
  SReportMargins = '여백이 용지보다 큽니다';

{$REGION 'helpers'}
function CamelCase(const AText: string): string;
begin
  Result := AText;
  if Result <> '' then
    Result := LowerCase(Result[1]) + Copy(Result, 2, MaxInt);
end;

{ haRight -> right, rbPageHeader -> pageHeader: without the lower-case prefix }
function EnumToText(const AEnumName: string): string;
begin
  var Start := 1;
  while (Start <= Length(AEnumName)) and CharInSet(AEnumName[Start], ['a'..'z']) do
    Inc(Start);
  Result := CamelCase(Copy(AEnumName, Start, MaxInt));
end;

function TextToEnum(AType: PTypeInfo; const AText: string): Integer;
begin
  var Data := GetTypeData(AType);
  for var I := Data.MinValue to Data.MaxValue do
    if SameText(EnumToText(GetEnumName(AType, I)), AText) then
      Exit(I);
  Result := -1;
end;

function BandKindName(AKind: TReportBandKind): string;
begin
  Result := EnumToText(GetEnumName(TypeInfo(TReportBandKind), Ord(AKind)));
end;

function TryReportColor(const AText: string; ADefault: TReportColor; out AColor: TReportColor): Boolean;
begin
  AColor := ADefault;
  var Text := Trim(AText);
  if Text = '' then
    Exit(True);
  if Text[1] <> '#' then
    Exit(False);

  Delete(Text, 1, 1);
  if Length(Text) = 3 then
    Text := Text[1] + Text[1] + Text[2] + Text[2] + Text[3] + Text[3];
  if Length(Text) = 6 then
    Text := Text + 'FF';

  var Number: Int64;
  Result := (Length(Text) = 8) and TryStrToInt64('$' + Text, Number);
  if Result then
    { RRGGBBAA -> AARRGGBB }
    AColor := Cardinal(Number shr 8) or (Cardinal(Number and $FF) shl 24);
end;

function ReportColorOf(const AText: string; ADefault: TReportColor): TReportColor;
begin
  if not TryReportColor(AText, ADefault, Result) then
    Result := ADefault;
end;

function ReportParameterValue(const AText: string): Variant;
begin
  if AText = '' then
    Exit(Null);

  var Number: Double;
  { 010-1234 and 007 are texts }
  if TryStrToFloat(AText, Number, TFormatSettings.Invariant) and
    ((AText[1] <> '0') or (Length(AText) = 1) or (AText[2] = '.')) then
    Exit(if Frac(Number) = 0 then Variant(Trunc(Number)) else Variant(Number));

  var YearPart, MonthPart, DayPart: Integer;
  var Day: TDateTime;
  if (Length(AText) = 10) and (AText[5] = '-') and (AText[8] = '-') and TryStrToInt(Copy(AText, 1, 4), YearPart) and
    TryStrToInt(Copy(AText, 6, 2), MonthPart) and TryStrToInt(Copy(AText, 9, 2), DayPart) and
    TryEncodeDate(YearPart, MonthPart, DayPart, Day) then
    Exit(VarFromDateTime(Day));

  Result := AText;
end;

{ One published property from a JSON value; False: the value does not fit it }
function SetFromJson(AElement: TPersistent; AProperty: PPropInfo; AItem: PJsonDataValue): Boolean;
begin
  Result := True;
  case AProperty.PropType^.Kind of
    tkFloat:
      begin
        if not (AItem.Typ in [jdtInt, jdtLong, jdtULong, jdtFloat]) then
          Exit(False);
        SetFloatProp(AElement, AProperty, AItem.FloatValue);
      end;

    tkInteger:
      begin
        if AItem.Typ <> jdtInt then
          Exit(False);
        SetOrdProp(AElement, AProperty, AItem.IntValue);
      end;

    tkBool:
      begin
        if AItem.Typ <> jdtBool then
          Exit(False);
        SetOrdProp(AElement, AProperty, Ord(AItem.BoolValue));
      end;

    tkEnumeration:
      begin
        var Ordinal := if AItem.Typ = jdtString then TextToEnum(AProperty.PropType, AItem.Value) else -1;
        if Ordinal < 0 then
          Exit(False);
        SetOrdProp(AElement, AProperty, Ordinal);
      end;

    tkSet:
      begin
        var Bits := 0;
        var ElementType: PTypeInfo := GetTypeData(AProperty.PropType).CompType;
        if AItem.Typ = jdtString then
        begin
          { "all" }
          if not SameText(AItem.Value, 'all') then
            Exit(False);
          Bits := (1 shl (GetTypeData(ElementType).MaxValue + 1)) - 1;
        end
        else if AItem.Typ = jdtArray then
        begin
          for var I := 0 to AItem.ArrayValue.Count - 1 do
          begin
            var Ordinal := TextToEnum(ElementType, AItem.ArrayValue.S[I]);
            if Ordinal < 0 then
              Exit(False);
            Bits := Bits or (1 shl Ordinal);
          end;
        end
        else
          Exit(False);
        SetOrdProp(AElement, AProperty, Bits);
      end;

    tkClass:
      begin
        var Lines := GetObjectProp(AElement, AProperty) as TStrings;
        Lines.Clear;
        if AItem.Typ = jdtString then
          Lines.Add(AItem.Value)
        else if AItem.Typ = jdtArray then
          for var I := 0 to AItem.ArrayValue.Count - 1 do
            Lines.Add(AItem.ArrayValue.S[I])
        else
          Exit(False);
      end;
  else
    { a text; a number written without quotes is taken as one }
    if AItem.Typ in [jdtArray, jdtObject] then
      Exit(False);
    SetUnicodeStrProp(AElement, AProperty, AItem.Value);
  end;
end;

procedure AddToJson(AElement, ADefault: TPersistent; AProperty: PPropInfo; AObject: TJsonObject);
begin
  if (AProperty.SetProc = nil) or not IsStoredProp(AElement, AProperty) then
    Exit;

  var Key := CamelCase(string(AProperty.Name));
  case AProperty.PropType^.Kind of
    tkFloat:
      begin
        var Number: Double := GetFloatProp(AElement, AProperty);
        if SameValue(Number, Double(GetFloatProp(ADefault, AProperty)), 1E-9) then
          Exit;
        { a dragged item's 12.300000001 is 12.3 }
        Number := RoundTo(Number, -4);
        if Frac(Number) = 0 then
          AObject.I[Key] := Trunc(Number)
        else
          AObject.F[Key] := Number;
      end;

    tkInteger:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.I[Key] := GetOrdProp(AElement, AProperty);

    tkBool:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.B[Key] := GetOrdProp(AElement, AProperty) <> 0;

    tkEnumeration:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.S[Key] := EnumToText(GetEnumName(AProperty.PropType, GetOrdProp(AElement, AProperty)));

    tkSet:
      begin
        var Bits := GetOrdProp(AElement, AProperty);
        if Bits = GetOrdProp(ADefault, AProperty) then
          Exit;
        var ElementType: PTypeInfo := GetTypeData(AProperty.PropType).CompType;
        var Highest := GetTypeData(ElementType).MaxValue;
        if Bits = (1 shl (Highest + 1)) - 1 then
          AObject.S[Key] := 'all'
        else
        begin
          var Members := AObject.A[Key];
          for var I := 0 to Highest do
            if Bits and (1 shl I) <> 0 then
              Members.Add(EnumToText(GetEnumName(ElementType, I)));
        end;
      end;

    tkClass:
      begin
        var Lines := GetObjectProp(AElement, AProperty) as TStrings;
        if Lines.Count = 0 then
          Exit;
        var Members := AObject.A[Key];
        for var Line in Lines do
          Members.Add(Line);
      end;
  else
    if GetUnicodeStrProp(AElement, AProperty) <> GetUnicodeStrProp(ADefault, AProperty) then
      AObject.S[Key] := GetUnicodeStrProp(AElement, AProperty);
  end;
end;

function SplitReportCondition(const ALine: string; out ACondition: string; AStyle: TReportStyle): Boolean;
begin
  var Arrow := Pos('=>', ALine);
  if Arrow = 0 then
    Exit(False);

  ACondition := Trim(Copy(ALine, 1, Arrow - 1));
  for var Setting in Copy(ALine, Arrow + 2, MaxInt).Split([';']) do
  begin
    if Trim(Setting) = '' then
      Continue;
    var Colon := Pos(':', Setting);
    if Colon = 0 then
      Exit(False);

    var Prop := GetPropInfo(TReportStyle, Trim(Copy(Setting, 1, Colon - 1)));
    var Value := Trim(Copy(Setting, Colon + 1, MaxInt));
    if Prop = nil then
      Exit(False);
    case Prop.PropType^.Kind of
      tkBool:
        SetOrdProp(AStyle, Prop, Ord(SameText(Value, 'true')));
      tkFloat:
        begin
          var Number: Double;
          if not TryStrToFloat(Value, Number, TFormatSettings.Invariant) then
            Exit(False);
          SetFloatProp(AStyle, Prop, Number);
        end;
      tkEnumeration:
        begin
          var Ordinal := TextToEnum(Prop.PropType, Value);
          if Ordinal < 0 then
            Exit(False);
          SetOrdProp(AStyle, Prop, Ordinal);
        end;
      tkSet:
        begin
          if not SameText(Value, 'all') and not SameText(Value, 'none') then
            Exit(False);
          SetOrdProp(AStyle, Prop, if SameText(Value, 'all') then 15 else 0);
        end;
    else
      SetUnicodeStrProp(AStyle, Prop, Value);
    end;
  end;
  Result := ACondition <> '';
end;
{$ENDREGION}

{$REGION 'TReportIssues'}
function TReportIssue.ToString: string;
begin
  Result := if Place = '' then Text else Place + ': ' + Text;
end;

procedure TReportIssues.Report(const APlace, AText: string; AWarning: Boolean);
begin
  var Issue: TReportIssue;
  Issue.Place := APlace;
  Issue.Text := AText;
  Issue.IsWarning := AWarning;
  Add(Issue);
end;

function TReportIssues.HasErrors: Boolean;
begin
  Result := False;
  for var Issue in Self do
    if not Issue.IsWarning then
      Exit(True);
end;

function TReportIssues.ToText: string;
begin
  Result := '';
  for var Issue in Self do
    Result := Result + (if Result = '' then '' else sLineBreak) + Issue.ToString;
end;
{$ENDREGION}

{$REGION 'TReportElement'}
constructor TReportElement.Create;
begin
  inherited Create;
end;

procedure TReportElement.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  for var I := 0 to AObject.Count - 1 do
  begin
    var Key := AObject.Names[I];
    { the kind, and what a class reads itself }
    if (Key = 'type') or (Key = 'items') or (Key = 'bands') or (Key.StartsWith('$')) or
      ((Self is TReportDocument) and ((Key = 'report') or (Key = 'styles') or (Key = 'parameters') or
      (Key = 'sampleData'))) then
      Continue;

    var Prop := GetPropInfo(ClassType, Key);
    if Prop = nil then
      AIssues.Report(APlace + '.' + Key, SRes(@SReportUnknownProperty))
    else if not SetFromJson(Self, Prop, AObject.Items[I]) then
      AIssues.Report(APlace + '.' + Key, SRes(@SReportBadValue, [Key]));
  end;
end;

procedure TReportElement.SaveToJson(AObject: TJsonObject);
begin
  var Defaults := TReportElementClass(ClassType).Create;
  try
    { a band's defaults follow its kind }
    if Self is TReportBand then
      TReportBand(Defaults).Kind := TReportBand(Self).Kind;

    var Properties: PPropList;
    var Count := GetPropList(PTypeInfo(ClassInfo), Properties);
    try
      { as declared: the name first, then the class's own }
      for var I := 0 to Count - 1 do
        AddToJson(Self, Defaults, Properties[I], AObject);
    finally
      FreeMem(Properties);
    end;
  finally
    Defaults.Free;
  end;
end;

procedure TReportElement.Assign(ASource: TPersistent);
begin
  if not (ASource is TReportElement) then
  begin
    inherited;
    Exit;
  end;

  var Carrier := TJsonObject.Create;
  var Issues := TReportIssues.Create;
  try
    TReportElement(ASource).SaveToJson(Carrier);
    LoadFromJson(Carrier, '', Issues);
  finally
    Issues.Free;
    Carrier.Free;
  end;
end;
{$ENDREGION}

{$REGION 'styles and items'}
constructor TReportStyle.Create;
begin
  inherited;
  FFrameWidth := 0.2;
end;

constructor TReportItem.Create;
begin
  inherited;
  FWidth := 30;
  FHeight := 6;
end;

procedure TReportItem.SaveToJson(AObject: TJsonObject);
begin
  AObject.S['type'] := TypeName;
  inherited;
end;

constructor TReportTextItem.Create;
begin
  inherited;
  FConditions := TStringList.Create;
  FPadding := 0.5;
  FLineSpacing := 1;
end;

destructor TReportTextItem.Destroy;
begin
  FConditions.Free;
  inherited;
end;

procedure TReportTextItem.SetConditions(AValue: TStrings);
begin
  FConditions.Assign(AValue);
end;

class function TReportTextItem.TypeName: string;
begin
  Result := 'text';
end;

constructor TReportLineItem.Create;
begin
  inherited;
  FDescending := True;
  FHeight := 0;
end;

class function TReportLineItem.TypeName: string;
begin
  Result := 'line';
end;

constructor TReportShapeItem.Create;
begin
  inherited;
  FRadius := 2;
  FFrame := [rsLeft, rsTop, rsRight, rsBottom];
  FHeight := 20;
end;

class function TReportShapeItem.TypeName: string;
begin
  Result := 'shape';
end;

class function TReportImageItem.TypeName: string;
begin
  Result := 'image';
end;

constructor TReportBarcodeItem.Create;
begin
  inherited;
  FSymbology := 'code128';
  FShowText := True;
  FHeight := 15;
end;

class function TReportBarcodeItem.TypeName: string;
begin
  Result := 'barcode';
end;

constructor TReportCheckItem.Create;
begin
  inherited;
  FWidth := 5;
  FHeight := 5;
end;

class function TReportCheckItem.TypeName: string;
begin
  Result := 'check';
end;

constructor TReportCrossTabItem.Create;
begin
  inherited;
  FRowFields := TStringList.Create;
  FColumnFields := TStringList.Create;
  FWidth := 190;
  FHeight := 24;
  FRowHeaderWidth := 30;
  FCellWidth := 22;
  FRowHeight := 6;
  FHeaderFill := '#EEEEEE';
  FRowTotals := True;
  FColumnTotals := True;
  FTotalCaption := '합계';
  FSorted := True;
end;

destructor TReportCrossTabItem.Destroy;
begin
  FColumnFields.Free;
  FRowFields.Free;
  inherited;
end;

procedure TReportCrossTabItem.SetRowFields(AValue: TStrings);
begin
  FRowFields.Assign(AValue);
end;

procedure TReportCrossTabItem.SetColumnFields(AValue: TStrings);
begin
  FColumnFields.Assign(AValue);
end;

class function TReportCrossTabItem.TypeName: string;
begin
  Result := 'crosstab';
end;
{$ENDREGION}

{$REGION 'TReportBand'}
constructor TReportBand.Create;
begin
  inherited;
  FItems := TObjectList<TReportItem>.Create;
  FBands := TObjectList<TReportBand>.Create;
  FColumnCount := 1;
  FHeight := 10;
end;

destructor TReportBand.Destroy;
begin
  FBands.Free;
  FItems.Free;
  inherited;
end;

procedure TReportBand.SetKind(AValue: TReportBandKind);
begin
  FKind := AValue;
  FRepeatOnPage := AValue = rbDataHeader;
end;

function TReportBand.IsRepeatStored: Boolean;
begin
  Result := FRepeatOnPage <> (FKind = rbDataHeader);
end;

function TReportBand.AddBand(AKind: TReportBandKind): TReportBand;
begin
  Result := TReportBand.Create;
  Result.Kind := AKind;
  Result.FParent := Self;
  FBands.Add(Result);
end;

function TReportBand.AddItem(AClass: TReportItemClass): TReportItem;
begin
  Result := AClass.Create;
  FItems.Add(Result);
end;

function TReportBand.ChildOf(AKind: TReportBandKind): TReportBand;
begin
  for var Band in FBands do
    if Band.Kind = AKind then
      Exit(Band);
  Result := nil;
end;

procedure LoadBands(ABands: TJsonArray; AParent: TReportBand; ATarget: TObjectList<TReportBand>; const APlace: string;
  AIssues: TReportIssues);
begin
  for var I := 0 to ABands.Count - 1 do
  begin
    var Place := SysUtils.Format('%sbands[%d]', [if APlace = '' then '' else APlace + '.', I]);
    if ABands.Types[I] <> jdtObject then
    begin
      AIssues.Report(Place, SRes(@SReportBadValue, ['bands']));
      Continue;
    end;

    var Source := ABands.O[I];
    var Ordinal := TextToEnum(TypeInfo(TReportBandKind), Source.S['type']);
    if Ordinal < 0 then
    begin
      AIssues.Report(Place + '.type', SRes(@SReportUnknownType, [Source.S['type']]));
      Continue;
    end;

    var Band := TReportBand.Create;
    Band.Kind := TReportBandKind(Ordinal);
    Band.FParent := AParent;
    ATarget.Add(Band);
    Band.LoadFromJson(Source, Place, AIssues);
  end;
end;

procedure TReportBand.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  inherited;

  if AObject.Contains('items') then
  begin
    var Sources := AObject.A['items'];
    for var I := 0 to Sources.Count - 1 do
    begin
      var Place := SysUtils.Format('%s.items[%d]', [APlace, I]);
      if Sources.Types[I] <> jdtObject then
      begin
        AIssues.Report(Place, SRes(@SReportBadValue, ['items']));
        Continue;
      end;

      var Source := Sources.O[I];
      var ItemClass: TReportItemClass := nil;
      for var Candidate in ReportItemClasses do
        if SameText(Candidate.TypeName, Source.S['type']) then
          ItemClass := Candidate;
      if ItemClass = nil then
        AIssues.Report(Place + '.type', SRes(@SReportUnknownType, [Source.S['type']]))
      else
        AddItem(ItemClass).LoadFromJson(Source, Place, AIssues);
    end;
  end;

  if AObject.Contains('bands') then
    LoadBands(AObject.A['bands'], Self, FBands, APlace, AIssues);
end;

procedure TReportBand.SaveToJson(AObject: TJsonObject);
begin
  AObject.S['type'] := BandKindName(FKind);
  inherited;
  if FItems.Count > 0 then
  begin
    var Target := AObject.A['items'];
    for var Item in FItems do
      Item.SaveToJson(Target.AddObject);
  end;
  if FBands.Count > 0 then
  begin
    var Target := AObject.A['bands'];
    for var Band in FBands do
      Band.SaveToJson(Target.AddObject);
  end;
end;

procedure TReportBand.Assign(ASource: TPersistent);
begin
  if ASource is TReportBand then
  begin
    FItems.Clear;
    FBands.Clear;
    Kind := TReportBand(ASource).Kind;
  end;
  inherited;
end;
{$ENDREGION}

{$REGION 'TReportDocument'}
constructor TReportDocument.Create;
begin
  inherited;
  FStyles := TObjectList<TReportStyle>.Create;
  FParameters := TObjectList<TReportParam>.Create;
  FBands := TObjectList<TReportBand>.Create;
  FPaper := 'A4';
  FPaperWidth := 210;
  FPaperHeight := 297;
  FMarginLeft := 10;
  FMarginTop := 10;
  FMarginRight := 10;
  FMarginBottom := 10;
  FFontName := '맑은 고딕';
  FFontSize := 10;
end;

destructor TReportDocument.Destroy;
begin
  FSampleData.Free;
  FBands.Free;
  FParameters.Free;
  FStyles.Free;
  inherited;
end;

procedure TReportDocument.Clear;
begin
  FBands.Clear;
  FParameters.Clear;
  FStyles.Clear;
  FreeAndNil(FSampleData);

  { the properties back to a new document's }
  var Fresh := TReportDocument.Create;
  try
    var Properties: PPropList;
    var Count := GetPropList(PTypeInfo(ClassInfo), Properties);
    try
      for var I := 0 to Count - 1 do
        SetPropValue(Self, Properties[I], GetPropValue(Fresh, Properties[I]));
    finally
      FreeMem(Properties);
    end;
  finally
    Fresh.Free;
  end;
end;

procedure TReportDocument.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  Clear;
  if not AObject.Contains('report') then
  begin
    AIssues.Report('', SRes(@SReportNotTemplate));
    Exit;
  end;
  if AObject.I['report'] > ReportFormatVersion then
  begin
    AIssues.Report('report', SRes(@SReportNewer, [AObject.I['report']]));
    Exit;
  end;

  inherited LoadFromJson(AObject, 'report', AIssues);

  if AObject.Contains('styles') then
    for var I := 0 to AObject.A['styles'].Count - 1 do
    begin
      var Style := TReportStyle.Create;
      FStyles.Add(Style);
      Style.LoadFromJson(AObject.A['styles'].O[I], SysUtils.Format('styles[%d]', [I]), AIssues);
    end;

  if AObject.Contains('parameters') then
    for var I := 0 to AObject.A['parameters'].Count - 1 do
    begin
      var Parameter := TReportParam.Create;
      FParameters.Add(Parameter);
      Parameter.LoadFromJson(AObject.A['parameters'].O[I], SysUtils.Format('parameters[%d]', [I]), AIssues);
    end;

  if AObject.Contains('bands') then
    LoadBands(AObject.A['bands'], nil, FBands, '', AIssues);
  if AObject.Contains('sampleData') and (AObject.Types['sampleData'] = jdtObject) then
    SetSampleData(AObject.O['sampleData'].ToJSON);
end;

procedure TReportDocument.SaveToJson(AObject: TJsonObject);
begin
  AObject.I['report'] := ReportFormatVersion;
  inherited;
  if FParameters.Count > 0 then
    for var Parameter in FParameters do
      Parameter.SaveToJson(AObject.A['parameters'].AddObject);
  if FStyles.Count > 0 then
    for var Style in FStyles do
      Style.SaveToJson(AObject.A['styles'].AddObject);
  for var Band in FBands do
    Band.SaveToJson(AObject.A['bands'].AddObject);
  if FSampleData <> nil then
    AObject.O['sampleData'].Assign(FSampleData);
end;

procedure TReportDocument.SetSampleData(const AText: string);
begin
  FreeAndNil(FSampleData);
  if Trim(AText) = '' then
    Exit;
  var Root := TJsonBaseObject.Parse(AText);
  if Root is TJsonObject then
    FSampleData := TJsonObject(Root)
  else
  begin
    Root.Free;
    raise EReportTemplate.CreateFmt(SRes(@SReportBadValue), ['sampleData']);
  end;
end;

procedure TReportDocument.LoadFromText(const AText: string; AIssues: TReportIssues);
begin
  var Issues := if AIssues <> nil then AIssues else TReportIssues.Create;
  try
    var Root := TJsonBaseObject.Parse(AText);
    try
      if Root is TJsonObject then
        LoadFromJson(TJsonObject(Root), '', Issues)
      else
        Issues.Report('', SRes(@SReportNotTemplate));
    finally
      Root.Free;
    end;

    if (AIssues = nil) and Issues.HasErrors then
      raise EReportTemplate.Create(Issues.ToText);
  finally
    if AIssues = nil then
      Issues.Free;
  end;
end;

procedure TReportDocument.LoadFromFile(const AFileName: string; AIssues: TReportIssues);
begin
  LoadFromText(TFile.ReadAllText(AFileName, TEncoding.UTF8), AIssues);
  FBaseFolder := ExtractFilePath(ExpandFileName(AFileName));
end;

function TReportDocument.ToText: string;
begin
  var Root := TJsonObject.Create;
  try
    SaveToJson(Root);
    Result := Root.ToJSON(False);
  finally
    Root.Free;
  end;
end;

procedure TReportDocument.SaveToFile(const AFileName: string);
begin
  { no byte order mark: git and other tools read it as plain UTF-8 }
  var Encoding := TUTF8Encoding.Create(False);
  try
    TFile.WriteAllText(AFileName, ToText, Encoding);
  finally
    Encoding.Free;
  end;
end;

procedure TReportDocument.GetPageSize(out AWidth, AHeight: Double);
const
  Sizes: array[0..6, 0..1] of Double = ((297, 420), (210, 297), (148, 210), (257, 364), (182, 257), (215.9, 279.4),
    (215.9, 355.6));
begin
  AWidth := FPaperWidth;
  AHeight := FPaperHeight;
  for var I := Low(ReportPaperNames) to High(ReportPaperNames) do
    if SameText(ReportPaperNames[I], FPaper) then
    begin
      AWidth := Sizes[I, 0];
      AHeight := Sizes[I, 1];
    end;

  if FLandscape then
  begin
    var Swapped := AWidth;
    AWidth := AHeight;
    AHeight := Swapped;
  end;
end;

function TReportDocument.ContentWidth: Double;
begin
  var PageHeight: Double;
  GetPageSize(Result, PageHeight);
  Result := Result - FMarginLeft - FMarginRight;
end;

function TReportDocument.FindStyle(const AStyleName: string): TReportStyle;
begin
  if AStyleName <> '' then
    for var Style in FStyles do
      if SameText(Style.Name, AStyleName) then
        Exit(Style);
  Result := nil;
end;

function TReportDocument.AddBand(AKind: TReportBandKind): TReportBand;
begin
  Result := TReportBand.Create;
  Result.Kind := AKind;
  FBands.Add(Result);
end;

procedure TReportDocument.VisitBands(const AVisit: TProc<TReportBand>);

  procedure Walk(ABands: TObjectList<TReportBand>);
  begin
    for var Band in ABands do
    begin
      AVisit(Band);
      Walk(Band.Bands);
    end;
  end;

begin
  Walk(FBands);
end;

function TReportDocument.UniqueName(const APrefix: string): string;
begin
  var Taken := TStringList.Create;
  try
    VisitBands(
      procedure(ABand: TReportBand)
      begin
        Taken.Add(ABand.Name);
        for var Item in ABand.Items do
          Taken.Add(Item.Name);
      end);
    var Number := 0;
    repeat
      Inc(Number);
      Result := APrefix + IntToStr(Number);
    until Taken.IndexOf(Result) < 0;
  finally
    Taken.Free;
  end;
end;

{ the names of an expression against the data's }
procedure CheckNames(ANames: TStrings; ADocument: TReportDocument; AData: TReportData; const APlace: string;
  AIssues: TReportIssues);
begin
  for var NameText in ANames do
  begin
    var Known := AData.Values.ContainsKey(LowerCase(NameText)) or (AData.FindTable(NameText) <> nil);
    for var SystemName in ReportSystemNames do
      Known := Known or SameText(SystemName, NameText);
    for var Parameter in ADocument.Parameters do
      Known := Known or SameText(Parameter.Name, NameText);
    for var Table in AData.Tables do
    begin
      Known := Known or (Table.ColumnOf(NameText) >= 0);
      { orders.items.qty: every split into a table and a column }
      for var I := 1 to Length(NameText) do
        if (NameText[I] = '.') and not Known then
        begin
          var TableName := Copy(NameText, 1, I - 1);
          Known := (SameText(Table.Caption, TableName) or Table.Caption.EndsWith('.' + TableName, True)) and
            (Table.ColumnOf(Copy(NameText, I + 1, MaxInt)) >= 0);
        end;
    end;
    if not Known then
      AIssues.Report(APlace, SRes(@SReportUnknownField, [NameText]));
  end;
end;

procedure TReportDocument.CheckBands(ABands: TObjectList<TReportBand>; const APlace: string; AData: TReportData;
  AIssues: TReportIssues);

  procedure CheckExpression(const AText, APlaceOf: string);
  begin
    if AText = '' then
      Exit;
    try
      var Expression := TReportExpression.Create(AText);
      var Names := TStringList.Create;
      try
        if AData <> nil then
        begin
          Expression.Root.CollectNames(Names);
          CheckNames(Names, Self, AData, APlaceOf, AIssues);
        end;
      finally
        Names.Free;
        Expression.Free;
      end;
    except
      on Error: EReportExpression do
        AIssues.Report(APlaceOf, Error.Message);
    end;
  end;

  procedure CheckText(const AText, APlaceOf: string);
  begin
    try
      var Template := TReportTextTemplate.Create(AText);
      var Names := TStringList.Create;
      try
        if AData <> nil then
          for var Part in Template.Parts do
            if Part.Expression <> nil then
            begin
              Names.Clear;
              Part.Expression.Root.CollectNames(Names);
              CheckNames(Names, Self, AData, APlaceOf, AIssues);
            end;
      finally
        Names.Free;
        Template.Free;
      end;
    except
      on Error: EReportExpression do
        AIssues.Report(APlaceOf, Error.Message);
    end;
  end;

  procedure CheckColor(const AText, APlaceOf: string);
  begin
    var Ignored: TReportColor;
    if not TryReportColor(AText, 0, Ignored) then
      AIssues.Report(APlaceOf, SRes(@SReportBadColor, [AText]));
  end;

begin
  var Room := ContentWidth;
  for var I := 0 to ABands.Count - 1 do
  begin
    var Band := ABands[I];
    var Place := SysUtils.Format('%sbands[%d]', [if APlace = '' then '' else APlace + '.', I]);

    { what stands where: rows' bands inside a data band, the page's outside }
    var Inside := Band.Parent <> nil;
    if (Band.Kind in [rbDataHeader, rbDataFooter, rbGroupHeader, rbGroupFooter]) and not Inside or
      (Band.Kind in [rbTitle, rbPageHeader, rbPageFooter, rbSummary, rbBackground]) and Inside or
      Inside and (Band.Parent.Kind <> rbData) then
      AIssues.Report(Place, SRes(@SReportBandPlace, [BandKindName(Band.Kind)]));

    if Band.Kind = rbData then
    begin
      if Band.Table = '' then
        AIssues.Report(Place + '.table', SRes(@SReportNoTable))
      else if (AData <> nil) and (AData.FindTable(Band.Table) = nil) then
        AIssues.Report(Place + '.table', SRes(@SReportUnknownTable, [Band.Table]));
    end;
    if (Band.Kind = rbGroupHeader) and (Band.Expression = '') then
      AIssues.Report(Place + '.expression', SRes(@SReportNoExpression));
    if (Band.Kind = rbGroupFooter) and Inside then
    begin
      var Found := False;
      for var Sibling in ABands do
        Found := Found or (Sibling.Kind = rbGroupHeader) and ((Band.Group = '') or SameText(Sibling.Name, Band.Group));
      if not Found then
        AIssues.Report(Place + '.group', SRes(@SReportNoGroup));
    end;
    if Band.Link <> '' then
      for var Pair in Band.Link.Split([',']) do
        if Length(Pair.Split(['='])) <> 2 then
          AIssues.Report(Place + '.link', SRes(@SReportBadLink, [Pair]));

    CheckExpression(Band.Expression, Place + '.expression');
    CheckExpression(Band.VisibleIf, Place + '.visibleIf');
    CheckExpression(Band.Filter, Place + '.filter');
    CheckColor(Band.Fill, Place + '.fill');
    CheckColor(Band.AlternateFill, Place + '.alternateFill');

    var BandRoom := if Band.ColumnCount > 1 then (Room - (Band.ColumnCount - 1) * Band.ColumnGap) / Band.ColumnCount
      else Room;
    for var J := 0 to Band.Items.Count - 1 do
    begin
      var Item := Band.Items[J];
      var ItemPlace := SysUtils.Format('%s.items[%d]', [Place, J]);
      CheckExpression(Item.VisibleIf, ItemPlace + '.visibleIf');
      CheckColor(Item.Color, ItemPlace + '.color');
      CheckColor(Item.Fill, ItemPlace + '.fill');
      CheckColor(Item.FrameColor, ItemPlace + '.frameColor');
      if (Band.Kind <> rbBackground) and ((Item.Left < -0.01) or (Item.Left + Item.Width > BandRoom + 0.01)) then
        AIssues.Report(ItemPlace, SRes(@SReportOutside), True);

      if Item is TReportTextItem then
      begin
        var TextItem := TReportTextItem(Item);
        CheckText(TextItem.Text, ItemPlace + '.text');
        if (TextItem.Style <> '') and (FindStyle(TextItem.Style) = nil) then
          AIssues.Report(ItemPlace + '.style', SRes(@SReportUnknownStyle, [TextItem.Style]));
        for var K := 0 to TextItem.Conditions.Count - 1 do
        begin
          var ConditionPlace := SysUtils.Format('%s.conditions[%d]', [ItemPlace, K]);
          var Condition: string;
          var Look := TReportStyle.Create;
          try
            if SplitReportCondition(TextItem.Conditions[K], Condition, Look) then
              CheckExpression(Condition, ConditionPlace)
            else
              AIssues.Report(ConditionPlace, SRes(@SReportBadCondition, [TextItem.Conditions[K]]));
          finally
            Look.Free;
          end;
        end;
      end
      else if Item is TReportBarcodeItem then
        CheckText(TReportBarcodeItem(Item).Text, ItemPlace + '.text')
      else if Item is TReportImageItem then
        CheckExpression(TReportImageItem(Item).Value, ItemPlace + '.value')
      else if Item is TReportCheckItem then
        CheckExpression(TReportCheckItem(Item).Value, ItemPlace + '.value')
      else if Item is TReportCrossTabItem then
      begin
        var CrossTab := TReportCrossTabItem(Item);
        if (AData <> nil) and (AData.FindTable(CrossTab.Table) = nil) then
          AIssues.Report(ItemPlace + '.table', SRes(@SReportUnknownTable, [CrossTab.Table]));
        for var Field in CrossTab.RowFields do
          CheckExpression(Field, ItemPlace + '.rowFields');
        for var Field in CrossTab.ColumnFields do
          CheckExpression(Field, ItemPlace + '.columnFields');
        CheckExpression(CrossTab.Value, ItemPlace + '.value');
        CheckExpression(CrossTab.Filter, ItemPlace + '.filter');
      end;
    end;

    CheckBands(Band.Bands, Place, AData, AIssues);
  end;
end;

procedure TReportDocument.Validate(AIssues: TReportIssues; AData: TReportData);
begin
  var KnownPaper := SameText(FPaper, 'custom');
  for var PaperName in ReportPaperNames do
    KnownPaper := KnownPaper or SameText(PaperName, FPaper);
  if not KnownPaper then
    AIssues.Report('report.paper', SRes(@SReportUnknownPaper, [FPaper]));

  var PageWidth, PageHeight: Double;
  GetPageSize(PageWidth, PageHeight);
  if (PageWidth - FMarginLeft - FMarginRight < 1) or (PageHeight - FMarginTop - FMarginBottom < 1) then
    AIssues.Report('report', SRes(@SReportMargins));

  var Names := TStringList.Create;
  try
    Names.CaseSensitive := False;
    VisitBands(
      procedure(ABand: TReportBand)
      begin
        if ABand.Name <> '' then
        begin
          if Names.IndexOf(ABand.Name) >= 0 then
            AIssues.Report('', SRes(@SReportDuplicate, [ABand.Name]));
          Names.Add(ABand.Name);
        end;
        for var Item in ABand.Items do
          if Item.Name <> '' then
          begin
            if Names.IndexOf(Item.Name) >= 0 then
              AIssues.Report('', SRes(@SReportDuplicate, [Item.Name]), True);
            Names.Add(Item.Name);
          end;
      end);
  finally
    Names.Free;
  end;

  CheckBands(FBands, '', AData, AIssues);
end;
{$ENDREGION}

var
  ReportingModelResStrings: array[0..18] of TResStringItem;

initialization
  ReportingModelResStrings[0].Res := @SReportUnknownProperty; ReportingModelResStrings[0].Name := 'SReportUnknownProperty';
  ReportingModelResStrings[1].Res := @SReportBadValue; ReportingModelResStrings[1].Name := 'SReportBadValue';
  ReportingModelResStrings[2].Res := @SReportUnknownType; ReportingModelResStrings[2].Name := 'SReportUnknownType';
  ReportingModelResStrings[3].Res := @SReportNotTemplate; ReportingModelResStrings[3].Name := 'SReportNotTemplate';
  ReportingModelResStrings[4].Res := @SReportNewer; ReportingModelResStrings[4].Name := 'SReportNewer';
  ReportingModelResStrings[5].Res := @SReportUnknownPaper; ReportingModelResStrings[5].Name := 'SReportUnknownPaper';
  ReportingModelResStrings[6].Res := @SReportUnknownStyle; ReportingModelResStrings[6].Name := 'SReportUnknownStyle';
  ReportingModelResStrings[7].Res := @SReportUnknownTable; ReportingModelResStrings[7].Name := 'SReportUnknownTable';
  ReportingModelResStrings[8].Res := @SReportUnknownField; ReportingModelResStrings[8].Name := 'SReportUnknownField';
  ReportingModelResStrings[9].Res := @SReportNoTable; ReportingModelResStrings[9].Name := 'SReportNoTable';
  ReportingModelResStrings[10].Res := @SReportNoExpression; ReportingModelResStrings[10].Name := 'SReportNoExpression';
  ReportingModelResStrings[11].Res := @SReportNoGroup; ReportingModelResStrings[11].Name := 'SReportNoGroup';
  ReportingModelResStrings[12].Res := @SReportBandPlace; ReportingModelResStrings[12].Name := 'SReportBandPlace';
  ReportingModelResStrings[13].Res := @SReportDuplicate; ReportingModelResStrings[13].Name := 'SReportDuplicate';
  ReportingModelResStrings[14].Res := @SReportOutside; ReportingModelResStrings[14].Name := 'SReportOutside';
  ReportingModelResStrings[15].Res := @SReportBadColor; ReportingModelResStrings[15].Name := 'SReportBadColor';
  ReportingModelResStrings[16].Res := @SReportBadCondition; ReportingModelResStrings[16].Name := 'SReportBadCondition';
  ReportingModelResStrings[17].Res := @SReportBadLink; ReportingModelResStrings[17].Name := 'SReportBadLink';
  ReportingModelResStrings[18].Res := @SReportMargins; ReportingModelResStrings[18].Name := 'SReportMargins';
  RegisterLangStrings('Reporting.Model', ReportingModelResStrings);

finalization
  UnregisterLangStrings(ReportingModelResStrings);

end.
