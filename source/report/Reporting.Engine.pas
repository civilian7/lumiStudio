unit Reporting.Engine;

{ A template and its data into pages: the bands walked, groups opened and closed, totals taken, texts laid out, pages
  broken. Every place is decided here; what draws the pages decides nothing. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Expressions,
  Reporting.Data,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.TextLayout,
  Reporting.Pages;
{$ENDREGION}

type
  EReportEngine = class(Exception);

  { a name the application answers itself; AHandled False leaves it to the data }
  TReportValueEvent = procedure(ASender: TObject; const AName: string; var AValue: Variant; var AHandled: Boolean)
    of object;
  TReportBandEvent = procedure(ASender: TObject; ABand: TReportBand; var AAllowed: Boolean) of object;

  TReportBarcodeImage = record
    { the bars in modules, within Width x Height }
    Bars: TArray<TReportRect>;
    Width, Height: Double;
    { a square code keeps its shape }
    IsMatrix: Boolean;
    Error: string;
  end;
  TReportBarcodeEncoder = function(const ASymbology, AText: string): TReportBarcodeImage;

  { A mark on a band, with what it takes of the band's height: where a page may be cut }
  TBandMark = record
    Mark: TReportMark;
    Top, Bottom: Double;
    { a box or an upright line: may be cut in two }
    Divisible: Boolean;
  end;

  { rows with a header of their own (a cross table): the header again when a page cuts them }
  TBandSection = record
    Top, HeaderHeight, Bottom: Double;
    Header: TArray<TBandMark>;
  end;

  TBandImage = class
  public
    Height: Double;
    Marks: TList<TBandMark>;
    Sections: TArray<TBandSection>;
    Repeats: TDictionary<TReportItem, string>;
    constructor Create;
    destructor Destroy; override;
  end;

  TGroupSpan = record
    Header: TReportBand;
    Footer: TReportBand;
    First, Last: Integer;
  end;

  { A data band under way: its rows and the one being printed }
  TRowContext = class
  public
    Serial: Integer;
    { nil: a table walked for a total alone }
    Band: TReportBand;
    Table: TReportTable;
    Rows: TArray<Integer>;
    Current: Integer;
    Groups: TArray<TGroupSpan>;
    OpenGroups: Integer;
    { an empty row of a form }
    Blank: Boolean;
    HeaderShown: Boolean;
    { the rows of this page, and the last one on paper }
    PageFirst, PageLast, LastPrinted: Integer;
  end;

  TTotalState = record
    Last: Integer;
    Count: Int64;
    Sum, Lowest, Highest: Variant;
  end;

  TTextLook = record
    Face: TReportFace;
    FontName: string;
    FontSize: Double;
    Bold, Italic, Underline, Strikeout: Boolean;
    Color, Fill, FrameColor: TReportColor;
    Frame: TReportSides;
    FrameWidth: Double;
    FrameStyle: TReportLineStyle;
  end;

  TReportEngine = class(TReportScope)
  private
    FDocument: TReportDocument;
    FData: TReportData;
    FParameters: TDictionary<string, Variant>;
    FOnGetValue: TReportValueEvent;
    FOnBandPrint: TReportBandEvent;

    FExpressions: TObjectDictionary<string, TReportExpression>;
    FTemplates: TObjectDictionary<string, TReportTextTemplate>;
    FConditions: TObjectDictionary<string, TReportStyle>;
    FLinks: TObjectDictionary<TReportBand, TObjectDictionary<string, TList<Integer>>>;
    FTotals: TDictionary<string, TTotalState>;
    FRoots: TObjectDictionary<TReportBand, TRowContext>;
    FContexts: TArray<TRowContext>;
    FNextSerial: Integer;

    FPages: TReportPages;
    FPage: TReportPage;
    FPageWidth, FPageHeight: Double;
    FRow: Double;
    FTop, FBottom: Double;
    FFooterHeight: Double;
    FColumn: Integer;
    FColumnHeight: Double;
    FPrinting: TReportBand;
    FRepeated: TDictionary<TReportItem, string>;
    FTotalPages: Integer;
    FTotalPagesUsed: Boolean;
    FStarted: TDateTime;
    FDesigning: Boolean;
    FEventSender: TObject;

    function ExpressionOf(const ASource: string): TReportExpression;
    function TemplateOf(const ASource: string): TReportTextTemplate;
    function IsTrue(const ASource: string): Boolean;

    { rows }
    function NewContext(ABand: TReportBand; ATable: TReportTable): TRowContext;
    procedure Push(AContext: TRowContext);
    function TableOf(const ACaption: string): TReportTable;
    function RootContext(ABand: TReportBand): TRowContext;
    function MainContext: TRowContext;
    function SelectRows(AContext: TRowContext; const ALink, AFilter, ASort: string): TArray<Integer>;
    function LinkedRows(ABand: TReportBand; ATable: TReportTable; const ALink: string): TArray<Integer>;
    procedure SortRows(AContext: TRowContext; const ASort: string);
    procedure FindGroups(AContext: TRowContext);
    function GroupEnd(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Integer;
    function FieldOf(AContext: TRowContext; const AName: string; out AValue: Variant): Boolean;
    function BandOfField(const AName: string): TReportBand;
    procedure Accumulate(AArgument: TReportNode; ATarget: TReportBand; AContext: TRowContext; AFirst, ALast: Integer;
      var ATotal: TTotalState);
    procedure FindRange(AContext: TRowContext; ATarget: TReportBand; const ARange: string; out AFirst, ALast: Integer);

    { a band's look }
    procedure ApplyStyle(var ALook: TTextLook; AStyle: TReportStyle);
    function LookOf(AItem: TReportItem): TTextLook;
    procedure AddBox(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const ALook: TTextLook);
    procedure AddLine(AImage: TBandImage; AItem: TReportItem; ALeft, ATop, ARight, ABottom: Double;
      const ALook: TTextLook);
    procedure AddTextLines(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const ALook: TTextLook;
      const ALayout: TReportTextLayout; AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding: Double;
      AAngle: Double = 0);
    procedure AddCaption(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const AText: string);
    procedure AddShape(AImage: TBandImage; AItem: TReportShapeItem; const ABounds: TReportRect);
    procedure AddImage(AImage: TBandImage; AItem: TReportImageItem; const ABounds: TReportRect);
    procedure AddBarcode(AImage: TBandImage; AItem: TReportBarcodeItem; const ABounds: TReportRect);
    procedure AddCheck(AImage: TBandImage; AItem: TReportCheckItem; const ABounds: TReportRect);
    function BuildCrossTab(AItem: TReportCrossTabItem): TBandImage;
    function TextOf(AItem: TReportTextItem): string;
    function BuildBand(ABand: TReportBand; AWidth: Double): TBandImage;
    function BandHeight(ABand: TReportBand): Double;

    { pages }
    function ContentWidth: Double;
    function ColumnWidth(ABand: TReportBand): Double;
    procedure StartPage;
    procedure EndPage;
    procedure NewPage;
    procedure FlushColumns;
    function AtTop: Boolean;
    procedure Emit(AImage: TBandImage; ALeft, ATop: Double);
    function Cut(AImage: TBandImage; ARoom: Double): TBandImage;
    function Allowed(ABand: TReportBand): Boolean;
    procedure PrintBand(ABand: TReportBand);
    procedure PrintRow(AContext: TRowContext);
    procedure PrintSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer);
    procedure PrintBlankRows(AContext: TRowContext);
    procedure PrintData(ABand: TReportBand);
    procedure RepeatHeaders;
    function MeasureSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Double;
    function MeasureData(ABand: TReportBand): Double;
    procedure Walk;
    procedure DesignBand(ABand: TReportBand);
  public
    constructor Create(ADocument: TReportDocument; AData: TReportData);
    destructor Destroy; override;
    { the caller frees the pages; AFonts stays its owner's (many runs with the same faces), nil: the pages' own }
    function Run(AFonts: TReportFonts = nil): TReportPages;
    { the bands as designed, a page each, in VisitBands' order: the texts as written, nothing evaluated, no data }
    function RunDesign(AFonts: TReportFonts = nil): TReportPages;
    procedure SetParameter(const AName: string; const AValue: Variant);
    function FindValue(const AName: string; out AValue: Variant): Boolean; override;
    function Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode; const ARange: string): Variant;
      override;
    property OnGetValue: TReportValueEvent read FOnGetValue write FOnGetValue;
    property OnBandPrint: TReportBandEvent read FOnBandPrint write FOnBandPrint;
    { what the events get as their sender: the component over the engine }
    property EventSender: TObject read FEventSender write FEventSender;
  end;

var
  { set by the unit that has the barcode library (Vcl.Report); nil: a barcode is left out with a warning }
  ReportBarcodeEncoder: TReportBarcodeEncoder;

{ width and height in pixels from the picture's own header: PNG, JPEG, GIF, BMP }
function ReportImageSize(const ABytes: TBytes; out AWidth, AHeight: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.Math,
  System.IOUtils,
  System.Generics.Defaults;
{$ENDREGION}

resourcestring
  SReportNoSuchTable = '리포트 데이터에 표가 없습니다: %s';
  SReportNoSuchRange = '집계 범위를 알 수 없습니다: %s';
  SReportNoRoom = '쪽에 내용을 둘 자리가 없습니다. 여백, 머리글, 바닥글의 높이를 확인하십시오';
  SReportItemError = '%s: %s';
  SReportFontReplaced = '글꼴 "%s" 이(가) 없거나 TrueType 이 아니어서 "%s" 으로 바꾸었습니다';
  SReportImageBad = '그림을 읽을 수 없습니다: %s';
  SReportNoBarcodes = '바코드 라이브러리가 연결되지 않아 바코드를 그리지 않았습니다';

const
  Tolerance = 0.01;
  TotalKinds: array[TReportTotalKind] of TReportAggregate = (raSum, raAvg, raMin, raMax, raCount);

{$REGION 'helpers'}
function ReportImageSize(const ABytes: TBytes; out AWidth, AHeight: Integer): Boolean;

  function Big(AOffset: Integer): Integer;
  begin
    Result := if AOffset + 1 < Length(ABytes) then (ABytes[AOffset] shl 8) or ABytes[AOffset + 1] else 0;
  end;

  function Small(AOffset: Integer): Integer;
  begin
    Result := if AOffset + 1 < Length(ABytes) then (ABytes[AOffset + 1] shl 8) or ABytes[AOffset] else 0;
  end;

begin
  AWidth := 0;
  AHeight := 0;
  if Length(ABytes) < 26 then
    Exit(False);

  if (Big(0) = $8950) and (Big(2) = $4E47) then
  begin
    AWidth := (Big(16) shl 16) or Big(18);
    AHeight := (Big(20) shl 16) or Big(22);
  end
  else if (ABytes[0] = Ord('G')) and (ABytes[1] = Ord('I')) then
  begin
    AWidth := Small(6);
    AHeight := Small(8);
  end
  else if (ABytes[0] = Ord('B')) and (ABytes[1] = Ord('M')) then
  begin
    AWidth := Small(18) or (Small(20) shl 16);
    AHeight := Abs(Small(22) or (Small(24) shl 16));
  end
  else if Big(0) = $FFD8 then
  begin
    var Place := 2;
    while Place + 9 < Length(ABytes) do
    begin
      if ABytes[Place] <> $FF then
        Exit(False);
      var Marker := ABytes[Place + 1];
      if (Marker in [$C0..$CF]) and not (Marker in [$C4, $C8, $CC]) then
      begin
        AHeight := Big(Place + 5);
        AWidth := Big(Place + 7);
        Break;
      end;
      Inc(Place, 2 + Big(Place + 2));
    end;
  end;
  Result := (AWidth > 0) and (AHeight > 0);
end;

{ at the commas outside brackets and quotes }
function SplitList(const AText: string): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var Quote := #0;
  var Start := 1;
  for var I := 1 to Length(AText) + 1 do
  begin
    if (I > Length(AText)) or ((AText[I] = ',') and (Depth = 0) and (Quote = #0)) then
    begin
      var Piece := Trim(Copy(AText, Start, I - Start));
      if Piece <> '' then
        Result := Result + [Piece];
      Start := I + 1;
    end
    else if Quote <> #0 then
    begin
      if AText[I] = Quote then
        Quote := #0;
    end
    else if (AText[I] = '''') or (AText[I] = '"') then
      Quote := AText[I]
    else if AText[I] = '(' then
      Inc(Depth)
    else if AText[I] = ')' then
      Dec(Depth);
  end;
end;

function IsInside(ABand, AAncestor: TReportBand): Boolean;
begin
  while ABand <> nil do
  begin
    if ABand = AAncestor then
      Exit(True);
    ABand := ABand.Parent;
  end;
  Result := False;
end;

procedure AddToTotal(var ATotal: TTotalState; const AValue: Variant; ACounted: Boolean);
begin
  if not ACounted then
    Exit;
  Inc(ATotal.Count);
  if ReportValueIsNull(AValue) then
    Exit;

  if ReportValueIsNull(ATotal.Lowest) or (CompareReportValues(AValue, ATotal.Lowest) < 0) then
    ATotal.Lowest := AValue;
  if ReportValueIsNull(ATotal.Highest) or (CompareReportValues(AValue, ATotal.Highest) > 0) then
    ATotal.Highest := AValue;
end;

function TotalOf(const ATotal: TTotalState; AKind: TReportAggregate): Variant;
begin
  case AKind of
    raSum: Result := ATotal.Sum;
    raAvg: Result := if ATotal.Count = 0 then Null else Variant(Double(ATotal.Sum) / ATotal.Count);
    raMin: Result := ATotal.Lowest;
    raMax: Result := ATotal.Highest;
  else
    Result := ATotal.Count;
  end;
end;

procedure ClearTotal(out ATotal: TTotalState);
begin
  ATotal.Last := -1;
  ATotal.Count := 0;
  ATotal.Sum := Int64(0);
  ATotal.Lowest := Null;
  ATotal.Highest := Null;
end;

constructor TBandImage.Create;
begin
  inherited Create;
  Marks := TList<TBandMark>.Create;
  Repeats := TDictionary<TReportItem, string>.Create;
end;

destructor TBandImage.Destroy;
begin
  Repeats.Free;
  Marks.Free;
  inherited;
end;
{$ENDREGION}

{$REGION 'life'}
constructor TReportEngine.Create(ADocument: TReportDocument; AData: TReportData);
begin
  inherited Create;
  FEventSender := Self;
  FDocument := ADocument;
  FData := AData;
  FParameters := TDictionary<string, Variant>.Create;
  FExpressions := TObjectDictionary<string, TReportExpression>.Create([doOwnsValues]);
  FTemplates := TObjectDictionary<string, TReportTextTemplate>.Create([doOwnsValues]);
  FConditions := TObjectDictionary<string, TReportStyle>.Create([doOwnsValues]);
  FLinks := TObjectDictionary<TReportBand, TObjectDictionary<string, TList<Integer>>>.Create([doOwnsValues]);
  FTotals := TDictionary<string, TTotalState>.Create;
  FRoots := TObjectDictionary<TReportBand, TRowContext>.Create([doOwnsValues]);
  FRepeated := TDictionary<TReportItem, string>.Create;
  for var Parameter in ADocument.Parameters do
    FParameters.AddOrSetValue(LowerCase(Parameter.Name), ReportParameterValue(Parameter.Value));
end;

destructor TReportEngine.Destroy;
begin
  FRepeated.Free;
  FRoots.Free;
  FTotals.Free;
  FLinks.Free;
  FConditions.Free;
  FTemplates.Free;
  FExpressions.Free;
  FParameters.Free;
  inherited;
end;

procedure TReportEngine.SetParameter(const AName: string; const AValue: Variant);
begin
  FParameters.AddOrSetValue(LowerCase(AName), AValue);
end;

function TReportEngine.ExpressionOf(const ASource: string): TReportExpression;
begin
  if not FExpressions.TryGetValue(ASource, Result) then
  begin
    Result := TReportExpression.Create(ASource);
    FExpressions.Add(ASource, Result);
  end;
end;

function TReportEngine.TemplateOf(const ASource: string): TReportTextTemplate;
begin
  if not FTemplates.TryGetValue(ASource, Result) then
  begin
    Result := TReportTextTemplate.Create(ASource);
    FTemplates.Add(ASource, Result);
  end;
end;

function TReportEngine.IsTrue(const ASource: string): Boolean;
begin
  Result := FDesigning or (ASource = '') or ReportValueIsTrue(ExpressionOf(ASource).Evaluate(Self));
end;
{$ENDREGION}

{$REGION 'rows'}
function TReportEngine.NewContext(ABand: TReportBand; ATable: TReportTable): TRowContext;
begin
  Result := TRowContext.Create;
  Inc(FNextSerial);
  Result.Serial := FNextSerial;
  Result.Band := ABand;
  Result.Table := ATable;
  Result.PageFirst := -1;
  Result.PageLast := -1;
  Result.LastPrinted := -1;
end;

procedure TReportEngine.Push(AContext: TRowContext);
begin
  FContexts := FContexts + [AContext];
end;

function TReportEngine.TableOf(const ACaption: string): TReportTable;
begin
  Result := FData.FindTable(ACaption);
  if Result = nil then
    raise EReportEngine.CreateFmt(SRes(@SReportNoSuchTable), [ACaption]);
end;

function TReportEngine.LinkedRows(ABand: TReportBand; ATable: TReportTable; const ALink: string): TArray<Integer>;
begin
  var Pairs := ALink.Split([',']);
  var ByKey: TObjectDictionary<string, TList<Integer>>;
  if not FLinks.TryGetValue(ABand, ByKey) then
  begin
    { the rows by their link columns, once }
    ByKey := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
    FLinks.Add(ABand, ByKey);
    for var I := 0 to ATable.RowCount - 1 do
    begin
      var Key := '';
      for var Pair in Pairs do
      begin
        var Column := ATable.ColumnOf(Trim(Pair.Split(['='])[0]));
        if Column < 0 then
          raise EReportEngine.CreateFmt(SRes(@SReportNoSuchTable), [ATable.Caption + '.' + Trim(Pair.Split(['='])[0])]);
        Key := Key + FormatReportValue(ATable[I, Column], '') + #1;
      end;
      var Rows: TList<Integer>;
      if not ByKey.TryGetValue(Key, Rows) then
      begin
        Rows := TList<Integer>.Create;
        ByKey.Add(Key, Rows);
      end;
      Rows.Add(I);
    end;
  end;

  var Wanted := '';
  for var Pair in Pairs do
    Wanted := Wanted + FormatReportValue(ExpressionOf(Trim(Pair.Split(['='])[1])).Evaluate(Self), '') + #1;
  var Found: TList<Integer>;
  Result := if ByKey.TryGetValue(Wanted, Found) then Found.ToArray else nil;
end;

{ the context's rows, chosen under the contexts open now: the row above decides }
function TReportEngine.SelectRows(AContext: TRowContext; const ALink, AFilter, ASort: string): TArray<Integer>;
begin
  var Table := AContext.Table;
  var Above: TRowContext := nil;
  for var Open in FContexts do
    if Table.Parent = Open.Table then
      Above := Open;

  if (Table.Parent <> nil) and (Above <> nil) then
  begin
    AContext.Rows := nil;
    if not Above.Blank and (Above.Current < Length(Above.Rows)) then
      AContext.Rows := Table.RowsUnder(Above.Rows[Above.Current]);
  end
  else if (ALink <> '') and (FContexts <> nil) then
    AContext.Rows := LinkedRows(AContext.Band, Table, ALink)
  else
  begin
    SetLength(AContext.Rows, Table.RowCount);
    for var I := 0 to Table.RowCount - 1 do
      AContext.Rows[I] := I;
  end;

  var Before := FContexts;
  Push(AContext);
  try
    if AFilter <> '' then
    begin
      var Kept := TList<Integer>.Create;
      try
        for var I := 0 to High(AContext.Rows) do
        begin
          AContext.Current := I;
          if IsTrue(AFilter) then
            Kept.Add(AContext.Rows[I]);
        end;
        AContext.Rows := Kept.ToArray;
      finally
        Kept.Free;
      end;
    end;
    if ASort <> '' then
      SortRows(AContext, ASort);
  finally
    FContexts := Before;
  end;
  AContext.Current := 0;
  Result := AContext.Rows;
end;

procedure TReportEngine.SortRows(AContext: TRowContext; const ASort: string);
begin
  var Parts := SplitList(ASort);
  var Descending: TArray<Boolean>;
  SetLength(Descending, Length(Parts));
  for var I := 0 to High(Parts) do
  begin
    Descending[I] := Parts[I].EndsWith(' desc', True);
    if Descending[I] then
      Parts[I] := Trim(Copy(Parts[I], 1, Length(Parts[I]) - 5))
    else if Parts[I].EndsWith(' asc', True) then
      Parts[I] := Trim(Copy(Parts[I], 1, Length(Parts[I]) - 4));
  end;

  var Keys: TArray<TArray<Variant>>;
  var Order: TArray<Integer>;
  SetLength(Keys, Length(AContext.Rows));
  SetLength(Order, Length(AContext.Rows));
  for var I := 0 to High(AContext.Rows) do
  begin
    AContext.Current := I;
    Order[I] := I;
    SetLength(Keys[I], Length(Parts));
    for var J := 0 to High(Parts) do
      Keys[I][J] := ExpressionOf(Parts[J]).Evaluate(Self);
  end;

  TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      for var K := 0 to High(Descending) do
      begin
        Result := CompareReportValues(Keys[ALeft][K], Keys[ARight][K]);
        if Descending[K] then
          Result := -Result;
        if Result <> 0 then
          Exit;
      end;
      { equal ones as they came }
      Result := ALeft - ARight;
    end));

  var Sorted: TArray<Integer>;
  SetLength(Sorted, Length(Order));
  for var I := 0 to High(Order) do
    Sorted[I] := AContext.Rows[Order[I]];
  AContext.Rows := Sorted;
end;

procedure TReportEngine.FindGroups(AContext: TRowContext);
begin
  AContext.Groups := nil;
  AContext.OpenGroups := 0;
  for var Band in AContext.Band.Bands do
    if Band.Kind = rbGroupHeader then
    begin
      var Span: TGroupSpan;
      Span.Header := Band;
      Span.Footer := nil;
      Span.First := 0;
      Span.Last := -1;
      AContext.Groups := AContext.Groups + [Span];
    end;

  { the footers: by name, else from the innermost out }
  for var Band in AContext.Band.Bands do
    if Band.Kind = rbGroupFooter then
      for var I := High(AContext.Groups) downto 0 do
        if (AContext.Groups[I].Footer = nil) and
          ((Band.Group = '') or SameText(Band.Group, AContext.Groups[I].Header.Name)) then
        begin
          AContext.Groups[I].Footer := Band;
          Break;
        end;
end;

function TReportEngine.GroupEnd(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Integer;
begin
  var Expression := ExpressionOf(AContext.Groups[ALevel].Header.Expression);
  var Before := AContext.Current;
  AContext.Current := AFirst;
  var Key := Expression.Evaluate(Self);
  Result := AFirst;
  while Result < ALast do
  begin
    AContext.Current := Result + 1;
    if CompareReportValues(Expression.Evaluate(Self), Key) <> 0 then
      Break;
    Inc(Result);
  end;
  AContext.Current := Before;
end;

{ a data band of the page's own level keeps its context to the end: a summary's totals, the last page's footer }
function TReportEngine.RootContext(ABand: TReportBand): TRowContext;
begin
  if FRoots.TryGetValue(ABand, Result) then
    Exit;

  Result := NewContext(ABand, TableOf(ABand.Table));
  FRoots.Add(ABand, Result);
  var Before := FContexts;
  FContexts := nil;
  try
    SelectRows(Result, '', ABand.Filter, ABand.Sort);
  finally
    FContexts := Before;
  end;
  FindGroups(Result);
end;

function TReportEngine.MainContext: TRowContext;
begin
  for var Band in FDocument.Bands do
    if Band.Kind = rbData then
      Exit(RootContext(Band));
  Result := nil;
end;
{$ENDREGION}

{$REGION 'names and totals'}
function TReportEngine.FieldOf(AContext: TRowContext; const AName: string; out AValue: Variant): Boolean;
begin
  var Column := AContext.Table.ColumnOf(AName);
  if Column < 0 then
  begin
    { Orders.Amount, items.qty for the table orders.items }
    for var I := Length(AName) downto 2 do
      if AName[I] = '.' then
      begin
        var Qualifier := Copy(AName, 1, I - 1);
        if SameText(AContext.Table.Caption, Qualifier) or AContext.Table.Caption.EndsWith('.' + Qualifier, True) then
        begin
          Column := AContext.Table.ColumnOf(Copy(AName, I + 1, MaxInt));
          Break;
        end;
      end;
  end;
  if Column < 0 then
    Exit(False);

  Result := True;
  if AContext.Blank or (AContext.Current < 0) or (AContext.Current >= Length(AContext.Rows)) then
    AValue := Null
  else
    AValue := AContext.Table[AContext.Rows[AContext.Current], Column];
end;

function TReportEngine.FindValue(const AName: string; out AValue: Variant): Boolean;
begin
  if Assigned(FOnGetValue) then
  begin
    var Handled := False;
    var Given: Variant := Null;
    FOnGetValue(FEventSender, AName, Given, Handled);
    if Handled then
    begin
      AValue := Given;
      Exit(True);
    end;
  end;

  for var I := High(FContexts) downto 0 do
    if FieldOf(FContexts[I], AName, AValue) then
      Exit(True);
  if FParameters.TryGetValue(LowerCase(AName), AValue) or FData.Values.TryGetValue(LowerCase(AName), AValue) then
    Exit(True);

  if SameText(AName, 'Page') then
    AValue := Int64(FPages.Count)
  else if SameText(AName, 'TotalPages') then
  begin
    FTotalPagesUsed := True;
    AValue := Int64(FTotalPages);
  end
  else if SameText(AName, 'Now') then
    AValue := VarFromDateTime(FStarted)
  else if SameText(AName, 'Today') then
    AValue := VarFromDateTime(Int(FStarted))
  else if SameText(AName, 'ReportTitle') then
    AValue := FDocument.Title
  else if SameText(AName, 'Row') or SameText(AName, 'GroupRow') or SameText(AName, 'RowCount') then
  begin
    AValue := Null;
    if FContexts <> nil then
    begin
      var Inner := FContexts[High(FContexts)];
      if SameText(AName, 'RowCount') then
        AValue := Int64(Length(Inner.Rows))
      else if not Inner.Blank then
        AValue := Int64(Inner.Current + 1 -
          (if SameText(AName, 'GroupRow') and (Inner.OpenGroups > 0) then Inner.Groups[Inner.OpenGroups - 1].First
          else 0));
    end;
  end
  else
  begin
    { outside its rows: the title's name of the first one, a table of one row (the company) }
    var Main := if FContexts = nil then MainContext else nil;
    if (Main <> nil) and FieldOf(Main, AName, AValue) then
      Exit(True);
    for var Table in FData.Tables do
    begin
      var Single := NewContext(nil, Table);
      try
        Single.Rows := if Table.RowCount > 0 then TArray<Integer>.Create(0) else nil;
        if (Pos('.', AName) > 0) and FieldOf(Single, AName, AValue) then
          Exit(True);
      finally
        Single.Free;
      end;
    end;
    Exit(False);
  end;
  Result := True;
end;

{ the data band that prints the rows a name belongs to; nil }
function TReportEngine.BandOfField(const AName: string): TReportBand;
begin
  for var I := High(FContexts) downto 0 do
  begin
    var Ignored: Variant;
    if (FContexts[I].Band <> nil) and FieldOf(FContexts[I], AName, Ignored) then
      Exit(FContexts[I].Band);
  end;

  var Found: TReportBand := nil;
  FDocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      if (Found <> nil) or (ABand.Kind <> rbData) then
        Exit;
      var Probe := NewContext(ABand, TableOf(ABand.Table));
      try
        var Ignored: Variant;
        if FieldOf(Probe, AName, Ignored) then
          Found := ABand;
      finally
        Probe.Free;
      end;
    end);
  Result := Found;
end;

{ The rows of ATarget under the context's rows AFirst..ALast. FContexts ends with the context }
procedure TReportEngine.Accumulate(AArgument: TReportNode; ATarget: TReportBand; AContext: TRowContext;
  AFirst, ALast: Integer; var ATotal: TTotalState);
begin
  var Place := AContext.Current;
  var WasBlank := AContext.Blank;
  AContext.Blank := False;
  try
    for var I := AFirst to ALast do
    begin
      AContext.Current := I;
      if AContext.Band = ATarget then
      begin
        var Value := if AArgument <> nil then AArgument.Evaluate(Self) else Null;
        var Counted := (AArgument = nil) or not ReportValueIsNull(Value);
        AddToTotal(ATotal, Value, Counted);
        if (AArgument <> nil) and Counted and not (VarType(Value) = varDate) and
          not (VarIsStr(Value) and (AArgument.Kind = rnName)) then
          ATotal.Sum := ATotal.Sum + ReportNumberOf(Value)
        else if VarIsStr(Value) then
        begin
          { a text column: MIN, MAX and COUNT take it, a sum takes the numbers among them }
          var Number: Double;
          if TryStrToFloat(VarToStr(Value), Number, TFormatSettings.Invariant) then
            ATotal.Sum := ATotal.Sum + Number;
        end;
        Continue;
      end;

      { one level down, on the way to the target }
      var Step := ATarget;
      while Step.Parent <> AContext.Band do
        Step := Step.Parent;
      var Below := NewContext(Step, TableOf(Step.Table));
      try
        SelectRows(Below, Step.Link, Step.Filter, '');
        var Before := FContexts;
        Push(Below);
        try
          Accumulate(AArgument, ATarget, Below, 0, High(Below.Rows), ATotal);
        finally
          FContexts := Before;
        end;
      finally
        Below.Free;
      end;
    end;
  finally
    AContext.Current := Place;
    AContext.Blank := WasBlank;
  end;
end;

procedure TReportEngine.FindRange(AContext: TRowContext; ATarget: TReportBand; const ARange: string;
  out AFirst, ALast: Integer);

  function OfPage: Boolean;
  begin
    Result := (FPrinting <> nil) and (FPrinting.Kind in [rbPageHeader, rbPageFooter, rbBackground]);
  end;

begin
  AFirst := 0;
  ALast := High(AContext.Rows);
  var Level := -1;

  if ARange = '' then
  begin
    if FPrinting = nil then
      Exit;
    if OfPage then
    begin
      AFirst := AContext.PageFirst;
      ALast := AContext.PageLast;
      if AFirst < 0 then
        ALast := AFirst - 1;
      Exit;
    end;

    if (FPrinting.Kind in [rbGroupHeader, rbGroupFooter]) and (FPrinting.Parent = AContext.Band) then
    begin
      for var I := 0 to High(AContext.Groups) do
        if (AContext.Groups[I].Header = FPrinting) or (AContext.Groups[I].Footer = FPrinting) then
          Level := I;
    end
    else if (ATarget <> AContext.Band) and IsInside(FPrinting, AContext.Band) and
      not ((FPrinting.Kind in [rbDataHeader, rbDataFooter]) and (FPrinting.Parent = AContext.Band)) then
    begin
      { on a row, the rows below it }
      AFirst := AContext.Current;
      ALast := AContext.Current;
      Exit;
    end;
  end
  else if SameText(ARange, 'page') then
  begin
    AFirst := AContext.PageFirst;
    ALast := AContext.PageLast;
    if AFirst < 0 then
      ALast := AFirst - 1;
    Exit;
  end
  else if SameText(ARange, 'running') then
  begin
    ALast := if OfPage or (FPrinting = nil) or not IsInside(FPrinting, AContext.Band) then AContext.LastPrinted
      else AContext.Current;
    Exit;
  end
  else if SameText(ARange, 'group') then
    Level := AContext.OpenGroups - 1
  else if not SameText(ARange, 'all') then
  begin
    for var I := 0 to High(AContext.Groups) do
      if SameText(AContext.Groups[I].Header.Name, ARange) then
        Level := I;
    if Level < 0 then
      raise EReportEngine.CreateFmt(SRes(@SReportNoSuchRange), [ARange]);
  end;

  if Level >= 0 then
  begin
    AFirst := AContext.Groups[Level].First;
    ALast := AContext.Groups[Level].Last;
  end;
end;

function TReportEngine.Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode;
  const ARange: string): Variant;
begin
  { whose rows? }
  var Target: TReportBand := nil;
  var Table: TReportTable := nil;
  if AArgument <> nil then
  begin
    var Names := TStringList.Create;
    try
      AArgument.CollectNames(Names);
      for var NameText in Names do
        if Target = nil then
          Target := BandOfField(NameText);

      if Target = nil then
        for var NameText in Names do
        begin
          { COUNT(Orders): the rows of a table }
          if (AArgument.Kind = rnName) and (AKind = raCount) and (FData.FindTable(NameText) <> nil) then
          begin
            Table := FData.FindTable(NameText);
            FDocument.VisitBands(
              procedure(ABand: TReportBand)
              begin
                if (Target = nil) and (ABand.Kind = rbData) and (FData.FindTable(ABand.Table) = Table) then
                  Target := ABand;
              end);
            AArgument := nil;
            Break;
          end;
          { a table no band prints }
          if Pos('.', NameText) > 0 then
            Table := FData.FindTable(Copy(NameText, 1, NameText.LastIndexOf('.')));
        end;
    finally
      Names.Free;
    end;
  end;

  var Total: TTotalState;
  if (Target = nil) and (Table <> nil) then
  begin
    ClearTotal(Total);
    var Loose := NewContext(nil, Table);
    var Before := FContexts;
    try
      SetLength(Loose.Rows, Table.RowCount);
      for var I := 0 to Table.RowCount - 1 do
        Loose.Rows[I] := I;
      FContexts := [Loose];
      Accumulate(AArgument, nil, Loose, 0, High(Loose.Rows), Total);
    finally
      FContexts := Before;
      Loose.Free;
    end;
    Exit(TotalOf(Total, AKind));
  end;

  { an open context of the target or above it, else the page level's }
  var Context: TRowContext := nil;
  var Depth := -1;
  for var I := 0 to High(FContexts) do
    if (Target = nil) or (FContexts[I].Band <> nil) and IsInside(Target, FContexts[I].Band) then
    begin
      Context := FContexts[I];
      Depth := I;
    end;
  if Context = nil then
  begin
    var Root := Target;
    while (Root <> nil) and (Root.Parent <> nil) do
      Root := Root.Parent;
    Context := if Root <> nil then RootContext(Root) else MainContext;
    if Context = nil then
      Exit(if AKind in [raSum, raCount] then Variant(Int64(0)) else Null);
  end;
  if Target = nil then
    Target := Context.Band;

  var First, Last: Integer;
  FindRange(Context, Target, ARange, First, Last);
  if Last < First then
    Exit(if AKind in [raSum, raCount] then Variant(Int64(0)) else Null);

  { a range that grows (running totals, page after page) goes on from where it was }
  var Key := Format('%x:%d:%d', [NativeUInt(ANode), Context.Serial, First]);
  if not FTotals.TryGetValue(Key, Total) or (Total.Last > Last) then
  begin
    ClearTotal(Total);
    Total.Last := First - 1;
  end;
  if Total.Last < Last then
  begin
    var Before := FContexts;
    var PrintingBefore := FPrinting;
    FContexts := if Depth >= 0 then Copy(FContexts, 0, Depth + 1) else TArray<TRowContext>.Create(Context);
    try
      Accumulate(AArgument, Target, Context, Total.Last + 1, Last, Total);
    finally
      FContexts := Before;
      FPrinting := PrintingBefore;
    end;
    Total.Last := Last;
    FTotals.AddOrSetValue(Key, Total);
  end;
  Result := TotalOf(Total, AKind);
end;
{$ENDREGION}

{$REGION 'marks'}
procedure TReportEngine.ApplyStyle(var ALook: TTextLook; AStyle: TReportStyle);
begin
  if AStyle.FontName <> '' then
    ALook.FontName := AStyle.FontName;
  if AStyle.FontSize > 0 then
    ALook.FontSize := AStyle.FontSize;
  ALook.Bold := ALook.Bold or AStyle.Bold;
  ALook.Italic := ALook.Italic or AStyle.Italic;
  ALook.Underline := ALook.Underline or AStyle.Underline;
  ALook.Strikeout := ALook.Strikeout or AStyle.Strikeout;
  ALook.Color := ReportColorOf(AStyle.Color, ALook.Color);
  ALook.Fill := ReportColorOf(AStyle.Fill, ALook.Fill);
  if AStyle.Frame <> [] then
    ALook.Frame := AStyle.Frame;
  ALook.FrameColor := ReportColorOf(AStyle.FrameColor, ALook.FrameColor);
  if not SameValue(AStyle.FrameWidth, 0.2, 1E-6) then
    ALook.FrameWidth := AStyle.FrameWidth;
  if AStyle.FrameStyle <> lsSolid then
    ALook.FrameStyle := AStyle.FrameStyle;
end;

function TReportEngine.LookOf(AItem: TReportItem): TTextLook;
begin
  Result.FontName := FDocument.FontName;
  Result.FontSize := FDocument.FontSize;
  Result.Bold := False;
  Result.Italic := False;
  Result.Underline := False;
  Result.Strikeout := False;
  Result.Color := $FF000000;
  Result.Fill := 0;
  Result.FrameColor := $FF000000;
  Result.Frame := [];
  Result.FrameWidth := 0.2;
  Result.FrameStyle := lsSolid;

  if AItem is TReportTextItem then
  begin
    var Shared := FDocument.FindStyle(TReportTextItem(AItem).Style);
    if Shared <> nil then
      ApplyStyle(Result, Shared);
  end;
  ApplyStyle(Result, AItem);

  if (AItem is TReportTextItem) and not FDesigning then
    for var Line in TReportTextItem(AItem).Conditions do
    begin
      var Condition: string;
      var Style: TReportStyle;
      if not FConditions.TryGetValue(Line, Style) then
      begin
        Style := TReportStyle.Create;
        FConditions.Add(Line, Style);
        SplitReportCondition(Line, Condition, Style);
        { the condition kept with its look }
        Style.Name := Condition;
      end;
      if (Style.Name <> '') and IsTrue(Style.Name) then
        ApplyStyle(Result, Style);
    end;

  Result.Face := FPages.Fonts.Face(Result.FontName, Result.Bold, Result.Italic);
end;

procedure AddMark(AImage: TBandImage; const AMark: TReportMark; ATop, ABottom: Double; ADivisible: Boolean = False);
begin
  var Placed: TBandMark;
  Placed.Mark := AMark;
  Placed.Top := ATop;
  Placed.Bottom := ABottom;
  Placed.Divisible := ADivisible;
  AImage.Marks.Add(Placed);
end;

function NewMark(AKind: TReportMarkKind; const ABounds: TReportRect; ASource: TReportItem): TReportMark;
begin
  Result := Default(TReportMark);
  Result.Kind := AKind;
  Result.Bounds := ABounds;
  Result.Source := NativeUInt(ASource);
end;

procedure TReportEngine.AddLine(AImage: TBandImage; AItem: TReportItem; ALeft, ATop, ARight, ABottom: Double;
  const ALook: TTextLook);
begin
  var Mark := NewMark(rmLine, TReportRect.Make(ALeft, ATop, ARight - ALeft, ABottom - ATop), AItem);
  Mark.Color := ALook.FrameColor;
  Mark.LineWidth := ALook.FrameWidth;
  Mark.LineStyle := ALook.FrameStyle;
  AddMark(AImage, Mark, Min(ATop, ABottom), Max(ATop, ABottom), SameValue(ALeft, ARight, 1E-6));
end;

{ the fill and the sides of a frame }
procedure TReportEngine.AddBox(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const ALook: TTextLook);
begin
  if ALook.Fill shr 24 <> 0 then
  begin
    var Mark := NewMark(rmFill, ABounds, AItem);
    Mark.Fill := ALook.Fill;
    AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom, True);
  end;

  if rsLeft in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Top, ABounds.Left, ABounds.Bottom, ALook);
  if rsRight in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Right, ABounds.Top, ABounds.Right, ABounds.Bottom, ALook);
  if rsTop in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Top, ALook);
  if rsBottom in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Bottom, ABounds.Right, ABounds.Bottom, ALook);
end;

procedure TReportEngine.AddTextLines(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const ALook: TTextLook; const ALayout: TReportTextLayout; AHorzAlign: TReportHorzAlign;
  AVertAlign: TReportVertAlign; APadding: Double; AAngle: Double);
begin
  if Length(ALayout.Lines) = 0 then
    Exit;

  { a quarter turn: laid out in the box on its side, turned around the middle }
  var Box := ABounds;
  if (AAngle = 90) or (AAngle = 270) then
    Box := TReportRect.Make(ABounds.Left + (ABounds.Width - ABounds.Height) / 2,
      ABounds.Top + (ABounds.Height - ABounds.Width) / 2, ABounds.Height, ABounds.Width);
  var Inner := TReportRect.Make(Box.Left + APadding, Box.Top + APadding, Max(Box.Width - 2 * APadding, 0),
    Max(Box.Height - 2 * APadding, 0));

  { the lines that fit; the first whatever its height }
  var Shown := Length(ALayout.Lines);
  while (Shown > 1) and (Shown * ALayout.LineHeight > Inner.Height + 0.1) do
    Dec(Shown);
  var Used := Shown * ALayout.LineHeight;
  var LineTop := Inner.Top;
  if AVertAlign = vaMiddle then
    LineTop := Inner.Top + (Inner.Height - Used) / 2
  else if AVertAlign = vaBottom then
    LineTop := Inner.Bottom - Used;

  for var I := 0 to Shown - 1 do
  begin
    var Line := ALayout.Lines[I];
    var Extra: Double := 0;
    var LineLeft := Inner.Left;
    case AHorzAlign of
      haCenter: LineLeft := Inner.Left + (Inner.Width - Line.Width) / 2;
      haRight: LineLeft := Inner.Right - Line.Width;
      haJustify:
        if not Line.EndsParagraph and (Line.SpaceCount > 0) then
          Extra := Max((Inner.Width - Line.Width) / Line.SpaceCount, 0);
    end;

    var TooWide := Line.Width > Inner.Width + 0.05;
    if TooWide then
      { its beginning, whatever the alignment }
      LineLeft := Inner.Left;
    for var Run in Line.Runs do
    begin
      var Mark := NewMark(rmText, TReportRect.Make(LineLeft, LineTop + ALayout.Ascent, Run.Width, ALayout.LineHeight),
        AItem);
      Mark.Text := Run.Text;
      Mark.Face := Run.Face;
      Mark.FontSize := ALook.FontSize;
      Mark.Color := ALook.Color;
      Mark.Underline := ALook.Underline;
      Mark.Strikeout := ALook.Strikeout;
      Mark.SpaceExtra := Extra;
      Mark.Angle := AAngle;
      Mark.PivotX := ABounds.Left + ABounds.Width / 2;
      Mark.PivotY := ABounds.Top + ABounds.Height / 2;
      if TooWide then
      begin
        Mark.Clipped := True;
        Mark.Clip := Box;
      end;

      if AAngle = 0 then
        AddMark(AImage, Mark, LineTop, LineTop + ALayout.LineHeight)
      else
        AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom);

      LineLeft := LineLeft + Run.Width;
      if Extra > 0 then
        for var Letter in Run.Text do
          if Letter = ' ' then
            LineLeft := LineLeft + Extra;
    end;
    LineTop := LineTop + ALayout.LineHeight;
  end;
end;

{ in the designer: what has no picture yet }
procedure TReportEngine.AddCaption(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const AText: string);
begin
  var Look := LookOf(AItem);
  Look.Color := $FF808080;
  AddTextLines(AImage, AItem, ABounds, Look, LayoutReportText(FPages.Fonts, Look.Face, Look.FontSize, AText,
    ABounds.Width, wrLetter), haCenter, vaMiddle, 0);
end;

procedure TReportEngine.AddShape(AImage: TBandImage; AItem: TReportShapeItem; const ABounds: TReportRect);
begin
  var Look := LookOf(AItem);
  if AItem.Shape = rshRectangle then
  begin
    AddBox(AImage, AItem, ABounds, Look);
    Exit;
  end;

  var Mark := NewMark(if AItem.Shape = rshEllipse then rmEllipse else rmRoundRect, ABounds, AItem);
  Mark.Fill := Look.Fill;
  Mark.Color := if Look.Frame = [] then 0 else Look.FrameColor;
  Mark.LineWidth := Look.FrameWidth;
  Mark.LineStyle := Look.FrameStyle;
  Mark.Radius := Min(AItem.Radius, Min(ABounds.Width, ABounds.Height) / 2);
  AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom);
end;

procedure TReportEngine.AddImage(AImage: TBandImage; AItem: TReportImageItem; const ABounds: TReportRect);
begin
  AddBox(AImage, AItem, ABounds, LookOf(AItem));

  var Bytes: TBytes := nil;
  try
    if FDesigning and (AItem.Value <> '') then
    begin
      AddCaption(AImage, AItem, ABounds, '[' + AItem.Value + ']');
      Exit;
    end;
    if AItem.Value <> '' then
      Bytes := ReportValueToBytes(ExpressionOf(AItem.Value).Evaluate(Self))
    else if AItem.Data <> '' then
      Bytes := ReportValueToBytes(AItem.Data)
    else if AItem.FileName <> '' then
      Bytes := TFile.ReadAllBytes(TPath.Combine(FDocument.BaseFolder, AItem.FileName));
  except
    on Error: Exception do
      FPages.Warnings.Add(SRes(@SReportImageBad, [Error.Message]));
  end;
  if Bytes = nil then
    Exit;

  var PixelWidth, PixelHeight: Integer;
  if not ReportImageSize(Bytes, PixelWidth, PixelHeight) then
  begin
    FPages.Warnings.Add(SRes(@SReportImageBad, [AItem.Name]));
    Exit;
  end;

  var Place := ABounds;
  if AItem.Fit <> ifStretch then
  begin
    var Scale: Double := Min(ABounds.Width / PixelWidth, ABounds.Height / PixelHeight);
    if AItem.Fit = ifCenter then
      { at 96 dots an inch, smaller only when it has to be }
      Scale := Min(Scale, 25.4 / 96);
    Place.Width := PixelWidth * Scale;
    Place.Height := PixelHeight * Scale;
    Place.Left := ABounds.Left + (ABounds.Width - Place.Width) / 2;
    Place.Top := ABounds.Top + (ABounds.Height - Place.Height) / 2;
  end;

  var Mark := NewMark(rmImage, Place, AItem);
  Mark.Image := FPages.AddImage(Bytes);
  AddMark(AImage, Mark, Place.Top, Place.Bottom);
end;

procedure TReportEngine.AddBarcode(AImage: TBandImage; AItem: TReportBarcodeItem; const ABounds: TReportRect);
begin
  var Look := LookOf(AItem);
  AddBox(AImage, AItem, ABounds, Look);
  { designed: a code that every symbology takes, unless the text is a fixed one }
  var Text := if not FDesigning then TemplateOf(AItem.Text).Evaluate(Self, '') else
    if Pos('[', AItem.Text) > 0 then '0123456789' else AItem.Text;
  if Text = '' then
    Exit;
  if not Assigned(ReportBarcodeEncoder) then
  begin
    FPages.Warnings.Add(SRes(@SReportNoBarcodes));
    Exit;
  end;

  var Code := ReportBarcodeEncoder(AItem.Symbology, Text);
  if (Code.Error <> '') or (Code.Width <= 0) or (Code.Height <= 0) then
  begin
    if FDesigning then
      AddCaption(AImage, AItem, ABounds, AItem.Symbology);
    FPages.Warnings.Add(SRes(@SReportItemError, [AItem.Name, Code.Error]));
    Exit;
  end;

  var Room := ABounds;
  if AItem.ShowText and not Code.IsMatrix then
  begin
    var Layout := LayoutReportText(FPages.Fonts, Look.Face, Look.FontSize, Text, ABounds.Width, wrNone);
    Room.Height := Max(Room.Height - Layout.LineHeight, 1);
    AddTextLines(AImage, AItem, TReportRect.Make(ABounds.Left, Room.Bottom, ABounds.Width, Layout.LineHeight), Look,
      Layout, haCenter, vaTop, 0);
  end;

  var ScaleX: Double := Room.Width / Code.Width;
  var ScaleY: Double := Room.Height / Code.Height;
  if Code.IsMatrix then
  begin
    ScaleX := Min(ScaleX, ScaleY);
    ScaleY := ScaleX;
    Room.Left := Room.Left + (Room.Width - Code.Width * ScaleX) / 2;
    Room.Top := Room.Top + (Room.Height - Code.Height * ScaleY) / 2;
    Room.Width := Code.Width * ScaleX;
    Room.Height := Code.Height * ScaleY;
  end;

  var Mark := NewMark(rmBars, Room, AItem);
  Mark.Fill := Look.Color;
  SetLength(Mark.Bars, Length(Code.Bars));
  for var I := 0 to High(Code.Bars) do
    Mark.Bars[I] := TReportRect.Make(Room.Left + Code.Bars[I].Left * ScaleX, Room.Top + Code.Bars[I].Top * ScaleY,
      Code.Bars[I].Width * ScaleX, Code.Bars[I].Height * ScaleY);
  AddMark(AImage, Mark, Room.Top, Room.Bottom);
end;

procedure TReportEngine.AddCheck(AImage: TBandImage; AItem: TReportCheckItem; const ABounds: TReportRect);
begin
  var Look := LookOf(AItem);
  var Side := Min(ABounds.Width, ABounds.Height);
  var Box := TReportRect.Make(ABounds.Left + (ABounds.Width - Side) / 2, ABounds.Top + (ABounds.Height - Side) / 2,
    Side, Side);
  Look.Frame := [rsLeft, rsTop, rsRight, rsBottom];
  AddBox(AImage, AItem, Box, Look);

  if (AItem.Value = '') or not IsTrue(AItem.Value) then
    Exit;
  Look.FrameColor := Look.Color;
  Look.FrameWidth := Max(Side * 0.1, 0.3);
  Look.FrameStyle := lsSolid;
  AddLine(AImage, AItem, Box.Left + Side * 0.2, Box.Top + Side * 0.5, Box.Left + Side * 0.42, Box.Top + Side * 0.75, Look);
  AddLine(AImage, AItem, Box.Left + Side * 0.42, Box.Top + Side * 0.75, Box.Left + Side * 0.82, Box.Top + Side * 0.24,
    Look);
end;
{$ENDREGION}

{$REGION 'the cross table'}
function TReportEngine.BuildCrossTab(AItem: TReportCrossTabItem): TBandImage;
type
  TKeyList = TList<TArray<Variant>>;
  TCellWriter = reference to procedure(ATarget: TBandImage; ABounds: TReportRect; AText: string;
    AAlign: TReportHorzAlign; AHeader: Boolean);

  function KeyOf(AFields: TStrings; out AText: string): TArray<Variant>;
  begin
    SetLength(Result, AFields.Count);
    AText := '';
    for var I := 0 to AFields.Count - 1 do
    begin
      Result[I] := ExpressionOf(AFields[I]).Evaluate(Self);
      AText := AText + FormatReportValue(Result[I], '') + #1;
    end;
  end;

  { the keys in order, and where each went }
  function SortKeys(AKeys: TKeyList): TArray<Integer>;
  begin
    SetLength(Result, AKeys.Count);
    for var I := 0 to High(Result) do
      Result[I] := I;
    if AItem.Sorted then
      TArray.Sort<Integer>(Result, TComparer<Integer>.Construct(
        function(const ALeft, ARight: Integer): Integer
        begin
          for var K := 0 to High(AKeys[ALeft]) do
          begin
            Result := CompareReportValues(AKeys[ALeft][K], AKeys[ARight][K]);
            if Result <> 0 then
              Exit;
          end;
          Result := ALeft - ARight;
        end));
  end;

  function SameUpTo(AKeys: TKeyList; AOne, AOther, ALevel: Integer): Boolean;
  begin
    Result := True;
    for var K := 0 to ALevel do
      if CompareReportValues(AKeys[AOne][K], AKeys[AOther][K]) <> 0 then
        Exit(False);
  end;

begin
  Result := TBandImage.Create;
  var RowKeys := TKeyList.Create;
  var ColumnKeys := TKeyList.Create;
  var RowPlaces := TDictionary<string, Integer>.Create;
  var ColumnPlaces := TDictionary<string, Integer>.Create;
  var Cells := TDictionary<Int64, TTotalState>.Create;
  var Context := NewContext(nil, TableOf(AItem.Table));
  var Before := FContexts;
  try
    { the totals: -1 is the totals' own row or column }
    SelectRows(Context, '', AItem.Filter, '');
    Push(Context);
    for var I := 0 to High(Context.Rows) do
    begin
      Context.Current := I;
      var RowText, ColumnText: string;
      var RowKey := KeyOf(AItem.RowFields, RowText);
      var ColumnKey := KeyOf(AItem.ColumnFields, ColumnText);
      var RowPlace, ColumnPlace: Integer;
      if not RowPlaces.TryGetValue(RowText, RowPlace) then
      begin
        RowPlace := RowKeys.Add(RowKey);
        RowPlaces.Add(RowText, RowPlace);
      end;
      if not ColumnPlaces.TryGetValue(ColumnText, ColumnPlace) then
      begin
        ColumnPlace := ColumnKeys.Add(ColumnKey);
        ColumnPlaces.Add(ColumnText, ColumnPlace);
      end;

      var Value := if AItem.Value = '' then Null else ExpressionOf(AItem.Value).Evaluate(Self);
      for var CellRow in TArray<Integer>.Create(RowPlace, -1) do
        for var CellColumn in TArray<Integer>.Create(ColumnPlace, -1) do
        begin
          var CellKey := Int64(CellRow + 1) shl 32 or Int64(CellColumn + 1);
          var Total: TTotalState;
          if not Cells.TryGetValue(CellKey, Total) then
            ClearTotal(Total);
          var Counted := (AItem.Value = '') or not ReportValueIsNull(Value);
          AddToTotal(Total, Value, Counted);
          if not ReportValueIsNull(Value) and (AItem.Total in [tkSum, tkAvg]) then
            Total.Sum := Total.Sum + ReportNumberOf(Value);
          Cells.AddOrSetValue(CellKey, Total);
        end;
    end;
    FContexts := Before;

    var RowOrder := SortKeys(RowKeys);
    var ColumnOrder := SortKeys(ColumnKeys);
    if AItem.RowTotals and (ColumnKeys.Count > 0) then
      ColumnOrder := ColumnOrder + [-1];
    if AItem.ColumnTotals and (RowKeys.Count > 0) then
      RowOrder := RowOrder + [-1];

    var Look := LookOf(AItem);
    Look.Frame := [rsLeft, rsTop, rsRight, rsBottom];
    var HeaderLook := Look;
    HeaderLook.Fill := ReportColorOf(AItem.HeaderFill, 0);
    HeaderLook.Face := FPages.Fonts.Face(Look.FontName, True, Look.Italic);

    var AddCell: TCellWriter :=
      procedure(ATarget: TBandImage; ABounds: TReportRect; AText: string; AAlign: TReportHorzAlign; AHeader: Boolean)
      begin
        var CellLook := if AHeader then HeaderLook else Look;
        AddBox(ATarget, AItem, ABounds, CellLook);
        AddTextLines(ATarget, AItem, ABounds, CellLook, LayoutReportText(FPages.Fonts, CellLook.Face, CellLook.FontSize,
          AText, ABounds.Width - 1.6, wrWord), AAlign, vaMiddle, 0.8);
      end;

    { as many columns side by side as the width holds; the rest in a block below }
    var Levels := Max(AItem.ColumnFields.Count, 1);
    var RowHeaders := AItem.RowHeaderWidth * AItem.RowFields.Count;
    var PerBlock := Max(Trunc((AItem.Width - RowHeaders + Tolerance) / Max(AItem.CellWidth, 1)), 1);
    var BlockTop: Double := 0;
    var FirstColumn := 0;
    while FirstColumn < Length(ColumnOrder) do
    begin
      var LastColumn := Min(FirstColumn + PerBlock, Length(ColumnOrder)) - 1;
      var Header := TBandImage.Create;
      try
        if AItem.RowFields.Count > 0 then
          AddCell(Header, TReportRect.Make(0, BlockTop, RowHeaders, Levels * AItem.RowHeight), '', haLeft, True);
        for var Level := 0 to Levels - 1 do
        begin
          var I := FirstColumn;
          while I <= LastColumn do
          begin
            var CellTop := BlockTop + Level * AItem.RowHeight;
            var CellLeft := RowHeaders + (I - FirstColumn) * AItem.CellWidth;
            if ColumnOrder[I] < 0 then
            begin
              if Level = 0 then
                AddCell(Header, TReportRect.Make(CellLeft, CellTop, AItem.CellWidth, Levels * AItem.RowHeight),
                  AItem.TotalCaption, haCenter, True);
              Inc(I);
              Continue;
            end;
            { equal ones above others are one cell }
            var Next := I + 1;
            if Level < Levels - 1 then
              while (Next <= LastColumn) and (ColumnOrder[Next] >= 0) and
                SameUpTo(ColumnKeys, ColumnOrder[I], ColumnOrder[Next], Level) do
                Inc(Next);
            var Caption := if AItem.ColumnFields.Count = 0 then '' else
              FormatReportValue(ColumnKeys[ColumnOrder[I]][Level], '');
            AddCell(Header, TReportRect.Make(CellLeft, CellTop, (Next - I) * AItem.CellWidth, AItem.RowHeight), Caption,
              haCenter, True);
            I := Next;
          end;
        end;

        var Section: TBandSection;
        Section.Top := BlockTop;
        Section.HeaderHeight := Levels * AItem.RowHeight;
        Section.Header := Header.Marks.ToArray;
        for var K := 0 to High(Section.Header) do
        begin
          Result.Marks.Add(Section.Header[K]);
        end;

        var RowTop := BlockTop + Section.HeaderHeight;
        for var I := 0 to High(RowOrder) do
        begin
          var IsTotal := RowOrder[I] < 0;
          if IsTotal then
          begin
            if AItem.RowFields.Count > 0 then
              AddCell(Result, TReportRect.Make(0, RowTop, RowHeaders, AItem.RowHeight), AItem.TotalCaption, haCenter,
                True);
          end
          else
            for var Level := 0 to AItem.RowFields.Count - 1 do
            begin
              { the outer ones once, over the rows they share }
              if (Level < AItem.RowFields.Count - 1) and (I > 0) and
                SameUpTo(RowKeys, RowOrder[I], RowOrder[I - 1], Level) then
                Continue;
              var Next := I + 1;
              if Level < AItem.RowFields.Count - 1 then
                while (Next <= High(RowOrder)) and (RowOrder[Next] >= 0) and
                  SameUpTo(RowKeys, RowOrder[I], RowOrder[Next], Level) do
                  Inc(Next);
              AddCell(Result, TReportRect.Make(Level * AItem.RowHeaderWidth, RowTop, AItem.RowHeaderWidth,
                (Next - I) * AItem.RowHeight), FormatReportValue(RowKeys[RowOrder[I]][Level], ''), haLeft, True);
            end;

          for var J := FirstColumn to LastColumn do
          begin
            var Total: TTotalState;
            var Caption := '';
            if Cells.TryGetValue(Int64(RowOrder[I] + 1) shl 32 or Int64(ColumnOrder[J] + 1), Total) then
              Caption := FormatReportValue(TotalOf(Total, TotalKinds[AItem.Total]), AItem.Format);
            AddCell(Result, TReportRect.Make(RowHeaders + (J - FirstColumn) * AItem.CellWidth, RowTop, AItem.CellWidth,
              AItem.RowHeight), Caption, haRight, IsTotal or (ColumnOrder[J] < 0));
          end;
          RowTop := RowTop + AItem.RowHeight;
        end;

        Section.Bottom := RowTop;
        Result.Sections := Result.Sections + [Section];
        Result.Height := RowTop;
        BlockTop := RowTop + 3;
        FirstColumn := LastColumn + 1;
      finally
        Header.Free;
      end;
    end;
  finally
    FContexts := Before;
    Context.Free;
    Cells.Free;
    ColumnPlaces.Free;
    RowPlaces.Free;
    ColumnKeys.Free;
    RowKeys.Free;
  end;
end;
{$ENDREGION}

{$REGION 'a band laid out'}
function TReportEngine.TextOf(AItem: TReportTextItem): string;
begin
  if FDesigning then
    Exit(AItem.Text);
  if (FContexts <> nil) and FContexts[High(FContexts)].Blank then
    Exit('');

  var Template := TemplateOf(AItem.Text);
  if AItem.HideZero and Template.IsSingleExpression then
  begin
    var Value := Template.Parts[0].Expression.Evaluate(Self);
    if ReportValueIsNull(Value) or VarIsNumeric(Value) and (Double(Value) = 0) then
      Exit('');
  end;
  Result := Template.Evaluate(Self, AItem.Format);
end;

procedure MoveMarks(AFrom, AInto: TBandImage; ALeft, ATop: Double);
begin
  for var Placed in AFrom.Marks do
  begin
    var Moved := Placed;
    Moved.Top := Moved.Top + ATop;
    Moved.Bottom := Moved.Bottom + ATop;
    Moved.Mark.Bounds.Left := Moved.Mark.Bounds.Left + ALeft;
    Moved.Mark.Bounds.Top := Moved.Mark.Bounds.Top + ATop;
    Moved.Mark.PivotX := Moved.Mark.PivotX + ALeft;
    Moved.Mark.PivotY := Moved.Mark.PivotY + ATop;
    Moved.Mark.Clip.Left := Moved.Mark.Clip.Left + ALeft;
    Moved.Mark.Clip.Top := Moved.Mark.Clip.Top + ATop;
    if Moved.Mark.Bars <> nil then
    begin
      Moved.Mark.Bars := Copy(Moved.Mark.Bars);
      for var I := 0 to High(Moved.Mark.Bars) do
      begin
        Moved.Mark.Bars[I].Left := Moved.Mark.Bars[I].Left + ALeft;
        Moved.Mark.Bars[I].Top := Moved.Mark.Bars[I].Top + ATop;
      end;
    end;
    AInto.Marks.Add(Moved);
  end;
end;

{ the header marks of a section are moved the same way }
function MovedMarks(const AMarks: TArray<TBandMark>; ALeft, ATop: Double): TArray<TBandMark>;
begin
  var Source := TBandImage.Create;
  var Target := TBandImage.Create;
  try
    Source.Marks.AddRange(AMarks);
    MoveMarks(Source, Target, ALeft, ATop);
    Result := Target.Marks.ToArray;
  finally
    Target.Free;
    Source.Free;
  end;
end;

function TReportEngine.BuildBand(ABand: TReportBand; AWidth: Double): TBandImage;
type
  TItemPlace = record
    Shown: Boolean;
    Top, Height: Double;
    Look: TTextLook;
    Layout: TReportTextLayout;
    Table: TBandImage;
  end;
begin
  Result := TBandImage.Create;
  var PrintingBefore := FPrinting;
  FPrinting := ABand;
  var Places: TArray<TItemPlace>;
  SetLength(Places, ABand.Items.Count);
  try
    { from the top down: what grew pushes down what stands below it }
    var Order: TArray<Integer>;
    SetLength(Order, ABand.Items.Count);
    for var I := 0 to High(Order) do
      Order[I] := I;
    TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := CompareValue(ABand.Items[ALeft].Top, ABand.Items[ARight].Top);
        if Result = 0 then
          Result := ALeft - ARight;
      end));

    var DesignBottom: Double := 0;
    var ActualBottom: Double := 0;
    for var Position := 0 to High(Order) do
    begin
      var ItemIndex := Order[Position];
      var Item := ABand.Items[ItemIndex];
      try
        Places[ItemIndex].Shown := IsTrue(Item.VisibleIf);
        Places[ItemIndex].Height := Item.Height;

        var Moved: Double := 0;
        var IsFirst := True;
        for var J := 0 to Position - 1 do
        begin
          var Above := ABand.Items[Order[J]];
          if Above.Top + Above.Height > Item.Top + Tolerance then
            Continue;
          var Change := Places[Order[J]].Top + Places[Order[J]].Height - (Above.Top + Above.Height);
          Moved := if IsFirst then Change else Max(Moved, Change);
          IsFirst := False;
        end;
        Places[ItemIndex].Top := Item.Top + Moved;

        if Item is TReportTextItem then
        begin
          var TextItem := TReportTextItem(Item);
          var Text := TextOf(TextItem);
          if TextItem.HideRepeated and not FDesigning then
          begin
            Result.Repeats.AddOrSetValue(Item, Text);
            var Earlier: string;
            if FRepeated.TryGetValue(Item, Earlier) and (Earlier = Text) then
              Text := '';
          end;

          Places[ItemIndex].Look := LookOf(Item);
          var OnSide := (TextItem.Angle = 90) or (TextItem.Angle = 270);
          var TextRoom := (if OnSide then Item.Height else Item.Width) - 2 * TextItem.Padding;
          Places[ItemIndex].Layout := LayoutReportText(FPages.Fonts, Places[ItemIndex].Look.Face,
            Places[ItemIndex].Look.FontSize, Text, TextRoom, TextItem.Wrap, TextItem.LineSpacing);
          var Needed := Places[ItemIndex].Layout.Height + 2 * TextItem.Padding;
          if not OnSide and not FDesigning and (TextItem.CanGrow and (Needed > Item.Height) or TextItem.CanShrink and
            (Needed < Item.Height)) then
            Places[ItemIndex].Height := Needed;
        end
        else if (Item is TReportCrossTabItem) and Places[ItemIndex].Shown and not FDesigning then
        begin
          Places[ItemIndex].Table := BuildCrossTab(TReportCrossTabItem(Item));
          Places[ItemIndex].Height := Places[ItemIndex].Table.Height;
        end;
      except
        on Error: Exception do
          raise EReportEngine.CreateFmt(SRes(@SReportItemError), [if Item.Name <> '' then Item.Name else
            BandKindName(ABand.Kind), Error.Message]);
      end;

      if not Places[ItemIndex].Shown and ABand.CanShrink then
        Places[ItemIndex].Height := 0;
      if not Item.Stretch then
      begin
        DesignBottom := Max(DesignBottom, Item.Top + Item.Height);
        ActualBottom := Max(ActualBottom, Places[ItemIndex].Top + Places[ItemIndex].Height);
      end;
    end;

    { the space under the lowest item stays }
    Result.Height := ActualBottom + (ABand.Height - DesignBottom);
    if not ABand.CanShrink then
      Result.Height := Max(Result.Height, ABand.Height);

    var Fill := ReportColorOf(ABand.Fill, 0);
    if (ABand.Kind = rbData) and (ABand.AlternateFill <> '') and (FContexts <> nil) and
      Odd(FContexts[High(FContexts)].Current) then
      Fill := ReportColorOf(ABand.AlternateFill, 0);
    if Fill shr 24 <> 0 then
    begin
      var Mark := NewMark(rmFill, TReportRect.Make(0, 0, AWidth, Result.Height), nil);
      Mark.Fill := Fill;
      AddMark(Result, Mark, 0, Result.Height, True);
    end;

    for var I := 0 to ABand.Items.Count - 1 do
    begin
      if not Places[I].Shown then
        Continue;
      var Item := ABand.Items[I];
      var Bounds := TReportRect.Make(Item.Left, Places[I].Top, Item.Width, Places[I].Height);
      if Item.Stretch then
        Bounds.Height := Max(Result.Height - Bounds.Top - Max(ABand.Height - Item.Top - Item.Height, 0), 0);

      if Item is TReportTextItem then
      begin
        var TextItem := TReportTextItem(Item);
        AddBox(Result, Item, Bounds, Places[I].Look);
        AddTextLines(Result, Item, Bounds, Places[I].Look, Places[I].Layout, TextItem.HorzAlign, TextItem.VertAlign,
          TextItem.Padding, TextItem.Angle);
      end
      else if Item is TReportLineItem then
      begin
        var Look := LookOf(Item);
        if TReportLineItem(Item).Descending then
          AddLine(Result, Item, Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Bottom, Look)
        else
          AddLine(Result, Item, Bounds.Left, Bounds.Bottom, Bounds.Right, Bounds.Top, Look);
      end
      else if Item is TReportShapeItem then
        AddShape(Result, TReportShapeItem(Item), Bounds)
      else if (FContexts <> nil) and FContexts[High(FContexts)].Blank then
        Continue
      else if Item is TReportImageItem then
        AddImage(Result, TReportImageItem(Item), Bounds)
      else if Item is TReportBarcodeItem then
        AddBarcode(Result, TReportBarcodeItem(Item), Bounds)
      else if Item is TReportCheckItem then
        AddCheck(Result, TReportCheckItem(Item), Bounds)
      else if FDesigning then
      begin
        var CrossTab := TReportCrossTabItem(Item);
        AddBox(Result, Item, Bounds, LookOf(Item));
        AddCaption(Result, Item, Bounds, Format('%s: %s / %s = %s', [CrossTab.Table, CrossTab.RowFields.CommaText,
          CrossTab.ColumnFields.CommaText, CrossTab.Value]));
      end
      else if Places[I].Table <> nil then
      begin
        MoveMarks(Places[I].Table, Result, Bounds.Left, Bounds.Top);
        for var Section in Places[I].Table.Sections do
        begin
          var Moved := Section;
          Moved.Top := Moved.Top + Bounds.Top;
          Moved.Bottom := Moved.Bottom + Bounds.Top;
          { kept with the header's top at 0: where it goes on the next page }
          Moved.Header := MovedMarks(Section.Header, Bounds.Left, -Section.Top);
          Result.Sections := Result.Sections + [Moved];
        end;
      end;
    end;
  finally
    FPrinting := PrintingBefore;
    for var Place in Places do
      Place.Table.Free;
  end;
end;

function TReportEngine.BandHeight(ABand: TReportBand): Double;
begin
  if (ABand = nil) or not IsTrue(ABand.VisibleIf) then
    Exit(0);
  var Image := BuildBand(ABand, ColumnWidth(ABand));
  try
    Result := Image.Height;
  finally
    Image.Free;
  end;
end;
{$ENDREGION}

{$REGION 'pages'}
function TReportEngine.ContentWidth: Double;
begin
  Result := FPageWidth - FDocument.MarginLeft - FDocument.MarginRight;
end;

function TReportEngine.ColumnWidth(ABand: TReportBand): Double;
begin
  Result := ContentWidth;
  if (ABand.Kind = rbData) and (ABand.ColumnCount > 1) then
    Result := (Result - (ABand.ColumnCount - 1) * ABand.ColumnGap) / ABand.ColumnCount;
end;

function TReportEngine.AtTop: Boolean;
begin
  Result := FRow <= FTop + Tolerance;
end;

procedure TReportEngine.Emit(AImage: TBandImage; ALeft, ATop: Double);
begin
  var Placed := TBandImage.Create;
  try
    MoveMarks(AImage, Placed, ALeft, ATop);
    for var Mark in Placed.Marks do
      FPage.Marks.Add(Mark.Mark);
  finally
    Placed.Free;
  end;
  for var Pair in AImage.Repeats do
    FRepeated.AddOrSetValue(Pair.Key, Pair.Value);
end;

function TReportEngine.Allowed(ABand: TReportBand): Boolean;
begin
  var PrintingBefore := FPrinting;
  FPrinting := ABand;
  try
    Result := IsTrue(ABand.VisibleIf);
  finally
    FPrinting := PrintingBefore;
  end;
  if Result and Assigned(FOnBandPrint) then
    FOnBandPrint(FEventSender, ABand, Result);
end;

procedure TReportEngine.StartPage;
begin
  FPage := TReportPage.Create(FPageWidth, FPageHeight);
  FPages.Pages.Add(FPage);
  FRow := FDocument.MarginTop;
  FRepeated.Clear;
  FColumn := 0;
  FColumnHeight := 0;

  for var Band in FDocument.Bands do
    if (Band.Kind = rbBackground) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, FPageWidth);
      try
        { from the paper's corner, under everything }
        Emit(Image, 0, 0);
      finally
        Image.Free;
      end;
    end;

  if FDocument.Watermark <> '' then
  begin
    { as wide as three quarters of the diagonal }
    var Face := FPages.Fonts.Face(FDocument.FontName, True, False);
    var Diagonal := Sqrt(Sqr(FPageWidth) + Sqr(FPageHeight));
    var Size := Min(Diagonal * 0.75 / Max(ReportTextWidth(FPages.Fonts, Face, 1, FDocument.Watermark), 0.01), 160);
    var Look := Default(TTextLook);
    Look.Face := Face;
    Look.FontSize := Size;
    Look.Color := $FFE6E6E6;
    var Image := TBandImage.Create;
    try
      AddTextLines(Image, nil, TReportRect.Make(-FPageWidth, 0, FPageWidth * 3, FPageHeight), Look,
        LayoutReportText(FPages.Fonts, Face, Size, FDocument.Watermark, 0, wrNone), haCenter, vaMiddle, 0, -45);
      Emit(Image, 0, 0);
    finally
      Image.Free;
    end;
  end;

  FFooterHeight := 0;
  for var Band in FDocument.Bands do
    if Band.Kind = rbPageFooter then
      FFooterHeight := FFooterHeight + BandHeight(Band);
  FBottom := FPageHeight - FDocument.MarginBottom - FFooterHeight;

  { the title before the first page's header }
  if FPages.Count = 1 then
    for var Band in FDocument.Bands do
      if Band.Kind = rbTitle then
      begin
        FTop := FRow;
        PrintBand(Band);
        if Band.NewPage then
        begin
          EndPage;
          StartPage;
          Exit;
        end;
      end;

  for var Band in FDocument.Bands do
    if (Band.Kind = rbPageHeader) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, ContentWidth);
      try
        Emit(Image, FDocument.MarginLeft, FRow);
        FRow := FRow + Image.Height;
      finally
        Image.Free;
      end;
    end;
  FTop := FRow;
  if FBottom - FTop < 1 then
    raise EReportEngine.Create(SRes(@SReportNoRoom));
end;

procedure TReportEngine.EndPage;
begin
  { a footer speaks of the rows above it, not of the one that did not fit }
  var Places: TArray<Integer>;
  SetLength(Places, Length(FContexts));
  for var I := 0 to High(FContexts) do
  begin
    Places[I] := FContexts[I].Current;
    if FContexts[I].LastPrinted >= 0 then
      FContexts[I].Current := FContexts[I].LastPrinted;
  end;

  var FooterRow := FBottom;
  for var Band in FDocument.Bands do
    if (Band.Kind = rbPageFooter) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, ContentWidth);
      try
        Emit(Image, FDocument.MarginLeft, FooterRow);
        FooterRow := FooterRow + Image.Height;
      finally
        Image.Free;
      end;
    end;

  for var I := 0 to High(FContexts) do
    FContexts[I].Current := Places[I];
  for var Root in FRoots.Values do
  begin
    Root.PageFirst := -1;
    Root.PageLast := -1;
  end;
end;

procedure TReportEngine.RepeatHeaders;
begin
  for var Context in FContexts do
  begin
    if Context.Band = nil then
      Continue;
    if Context.HeaderShown then
      for var Band in Context.Band.Bands do
        if (Band.Kind = rbDataHeader) and Band.RepeatOnPage and Allowed(Band) then
        begin
          var Image := BuildBand(Band, ContentWidth);
          try
            Emit(Image, FDocument.MarginLeft, FRow);
            FRow := FRow + Image.Height;
          finally
            Image.Free;
          end;
        end;
    for var I := 0 to Context.OpenGroups - 1 do
      if Context.Groups[I].Header.RepeatOnPage and Allowed(Context.Groups[I].Header) then
      begin
        var Image := BuildBand(Context.Groups[I].Header, ContentWidth);
        try
          Emit(Image, FDocument.MarginLeft, FRow);
          FRow := FRow + Image.Height;
        finally
          Image.Free;
        end;
      end;
  end;
  FTop := FRow;
  if FBottom - FTop < 1 then
    raise EReportEngine.Create(SRes(@SReportNoRoom));
end;

procedure TReportEngine.NewPage;
begin
  EndPage;
  StartPage;
  RepeatHeaders;
end;

procedure TReportEngine.FlushColumns;
begin
  if FColumn > 0 then
  begin
    FRow := FRow + FColumnHeight;
    FColumn := 0;
    FColumnHeight := 0;
  end;
end;

{ AImage keeps what is above the cut; the rest is given back, from 0 }
function TReportEngine.Cut(AImage: TBandImage; ARoom: Double): TBandImage;
begin
  { not through a line of text or a picture: up to its top }
  var Place := ARoom;
  var Moved: Boolean;
  repeat
    Moved := False;
    for var Mark in AImage.Marks do
      if not Mark.Divisible and (Mark.Top < Place - Tolerance) and (Mark.Bottom > Place + Tolerance) then
      begin
        Place := Mark.Top;
        Moved := True;
      end;
  until not Moved;

  { and a header is not left without a row }
  for var Section in AImage.Sections do
    if (Place > Section.Top + Tolerance) and (Place <= Section.Top + Section.HeaderHeight + Tolerance) and
      (Section.Top > 1) then
      Place := Section.Top;
  if Place < 1 then
    { taller than the page itself: cut where the page ends }
    Place := ARoom;

  Result := TBandImage.Create;
  Result.Height := AImage.Height - Place;
  var Shift := -Place;
  for var Section in AImage.Sections do
  begin
    if Section.Bottom <= Place + Tolerance then
      Continue;
    var Rest := Section;
    if Section.Top + Section.HeaderHeight <= Place + Tolerance then
    begin
      { the table goes on: its header first }
      Shift := Shift + Section.HeaderHeight;
      Result.Height := Result.Height + Section.HeaderHeight;
      Result.Marks.AddRange(Section.Header);
      Rest.Top := 0;
      Rest.Bottom := Section.Bottom + Shift;
    end
    else
    begin
      Rest.Top := Section.Top + Shift;
      Rest.Bottom := Section.Bottom + Shift;
    end;
    Result.Sections := Result.Sections + [Rest];
  end;

  var Kept := TBandImage.Create;
  var Below := TBandImage.Create;
  try
    for var Mark in AImage.Marks do
    begin
      if Mark.Bottom <= Place + Tolerance then
        Kept.Marks.Add(Mark)
      else if Mark.Top >= Place - Tolerance then
        Below.Marks.Add(Mark)
      else if not Mark.Divisible then
        Kept.Marks.Add(Mark)
      else
      begin
        var Upper := Mark;
        var Lower := Mark;
        Upper.Bottom := Place;
        Upper.Mark.Bounds.Top := Mark.Top;
        Upper.Mark.Bounds.Height := Place - Mark.Top;
        Lower.Top := Place;
        Lower.Mark.Bounds.Top := Place;
        Lower.Mark.Bounds.Height := Mark.Bottom - Place;
        Kept.Marks.Add(Upper);
        Below.Marks.Add(Lower);
      end;
    end;
    MoveMarks(Below, Result, 0, Shift);
    AImage.Marks.Clear;
    AImage.Marks.AddRange(Kept.Marks);
    AImage.Height := Place;
  finally
    Below.Free;
    Kept.Free;
  end;
end;

procedure TReportEngine.PrintBand(ABand: TReportBand);
begin
  if (ABand = nil) or not Allowed(ABand) then
    Exit;
  FlushColumns;

  var Image := BuildBand(ABand, ContentWidth);
  try
    if (Image.Height > FBottom - FRow + Tolerance) and not AtTop and not ABand.CanSplit then
    begin
      { a cross table may begin here if its header and a row fit: it is made to be cut }
      var Tabular := (Length(Image.Sections) > 0) and (Image.Height > FBottom - FTop) and
        (FBottom - FRow > Image.Sections[0].Top + Image.Sections[0].HeaderHeight * 3);
      if not Tabular then
      begin
        NewPage;
        { again: the page's number, a value that was hidden as repeated }
        FreeAndNil(Image);
        Image := BuildBand(ABand, ContentWidth);
      end;
    end;

    while Image.Height > FBottom - FRow + Tolerance do
    begin
      if (FBottom - FRow < 1) and not AtTop then
      begin
        NewPage;
        Continue;
      end;
      var Rest := Cut(Image, FBottom - FRow);
      try
        Emit(Image, FDocument.MarginLeft, FRow);
        FRow := FBottom;
        NewPage;
      except
        Rest.Free;
        raise;
      end;
      Image.Free;
      Image := Rest;
    end;

    Emit(Image, FDocument.MarginLeft, FRow);
    FRow := FRow + Image.Height;
  finally
    Image.Free;
  end;
end;

procedure TReportEngine.PrintRow(AContext: TRowContext);
begin
  var Band := AContext.Band;
  if Band.ColumnCount > 1 then
  begin
    if Allowed(Band) then
    begin
      var Width := ColumnWidth(Band);
      var Image := BuildBand(Band, Width);
      try
        if (Image.Height > FBottom - FRow + Tolerance) and not (AtTop and (FColumn = 0)) then
        begin
          if FColumn > 0 then
            FlushColumns;
          NewPage;
          FreeAndNil(Image);
          Image := BuildBand(Band, Width);
        end;
        Emit(Image, FDocument.MarginLeft + FColumn * (Width + Band.ColumnGap), FRow);
        FColumnHeight := Max(FColumnHeight, Image.Height);
        Inc(FColumn);
        if FColumn = Band.ColumnCount then
          FlushColumns;
      finally
        Image.Free;
      end;
    end;
  end
  else
    PrintBand(Band);

  if AContext.Blank then
    Exit;
  if AContext.PageFirst < 0 then
    AContext.PageFirst := AContext.Current;
  AContext.PageLast := AContext.Current;
  AContext.LastPrinted := AContext.Current;

  for var Child in Band.Bands do
    if Child.Kind = rbData then
      PrintData(Child);
end;

function TReportEngine.MeasureData(ABand: TReportBand): Double;
begin
  Result := 0;
  var Context := NewContext(ABand, TableOf(ABand.Table));
  var Before := FContexts;
  try
    SelectRows(Context, ABand.Link, ABand.Filter, ABand.Sort);
    if Context.Rows = nil then
      Exit;
    FindGroups(Context);
    Push(Context);
    for var Child in ABand.Bands do
      if Child.Kind in [rbDataHeader, rbDataFooter] then
        Result := Result + BandHeight(Child);
    Result := Result + MeasureSpan(Context, 0, 0, High(Context.Rows));
  finally
    FContexts := Before;
    Context.Free;
  end;
end;

function TReportEngine.MeasureSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Double;
begin
  Result := 0;
  var Place := AContext.Current;
  var OpenBefore := AContext.OpenGroups;
  var GroupsBefore := Copy(AContext.Groups);

  if ALevel >= Length(AContext.Groups) then
    for var I := AFirst to ALast do
    begin
      AContext.Current := I;
      var RowHeight := BandHeight(AContext.Band);
      if (AContext.Band.ColumnCount <= 1) or ((I - AFirst) mod AContext.Band.ColumnCount = 0) then
        Result := Result + RowHeight;
      for var Child in AContext.Band.Bands do
        if Child.Kind = rbData then
          Result := Result + MeasureData(Child);
    end
  else
  begin
    var First := AFirst;
    while First <= ALast do
    begin
      var Last := GroupEnd(AContext, ALevel, First, ALast);
      AContext.Groups[ALevel].First := First;
      AContext.Groups[ALevel].Last := Last;
      AContext.OpenGroups := ALevel + 1;
      AContext.Current := First;
      Result := Result + BandHeight(AContext.Groups[ALevel].Header) + MeasureSpan(AContext, ALevel + 1, First, Last);
      AContext.Current := Last;
      Result := Result + BandHeight(AContext.Groups[ALevel].Footer);
      First := Last + 1;
    end;
  end;

  AContext.Current := Place;
  AContext.OpenGroups := OpenBefore;
  AContext.Groups := GroupsBefore;
end;

procedure TReportEngine.PrintSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer);
begin
  if ALevel >= Length(AContext.Groups) then
  begin
    for var I := AFirst to ALast do
    begin
      AContext.Current := I;
      PrintRow(AContext);
    end;
    FlushColumns;
    Exit;
  end;

  var First := AFirst;
  while First <= ALast do
  begin
    AContext.Current := First;
    AContext.OpenGroups := ALevel;
    var Last := GroupEnd(AContext, ALevel, First, ALast);
    AContext.Groups[ALevel].First := First;
    AContext.Groups[ALevel].Last := Last;
    var Header := AContext.Groups[ALevel].Header;

    if Header.NewPage and (First > 0) and not AtTop then
      NewPage
    else if not AtTop then
    begin
      { the whole group on one page when asked; its header with the first row always }
      var Needed: Double := 0;
      if Header.KeepTogether then
        Needed := MeasureSpan(AContext, ALevel, First, Last);
      if (Needed = 0) or (Needed > FBottom - FTop) then
      begin
        AContext.OpenGroups := ALevel + 1;
        Needed := BandHeight(Header);
        for var Inner := ALevel + 1 to High(AContext.Groups) do
          Needed := Needed + BandHeight(AContext.Groups[Inner].Header);
        Needed := Needed + BandHeight(AContext.Band);
        AContext.OpenGroups := ALevel;
      end;
      if Needed > FBottom - FRow + Tolerance then
        NewPage;
    end;

    FRepeated.Clear;
    { printed within its own group; open for the pages to come only after it }
    PrintBand(Header);
    AContext.OpenGroups := ALevel + 1;
    PrintSpan(AContext, ALevel + 1, First, Last);

    AContext.OpenGroups := ALevel + 1;
    AContext.Current := Last;
    PrintBand(AContext.Groups[ALevel].Footer);
    AContext.OpenGroups := ALevel;
    First := Last + 1;
  end;
end;

procedure TReportEngine.PrintBlankRows(AContext: TRowContext);
begin
  var Band := AContext.Band;
  var Missing := Band.MinRows - Length(AContext.Rows);
  if (Missing <= 0) and not Band.FillPage then
    Exit;

  var FooterHeight: Double := 0;
  for var Child in Band.Bands do
    if Child.Kind = rbDataFooter then
      FooterHeight := FooterHeight + BandHeight(Child);

  var Place := AContext.Current;
  AContext.Blank := True;
  try
    AContext.Current := Length(AContext.Rows);
    while Missing > 0 do
    begin
      PrintRow(AContext);
      AContext.Current := AContext.Current + 1;
      Dec(Missing);
    end;

    if Band.FillPage then
    begin
      var RowHeight := Max(BandHeight(Band), 1);
      while FRow + RowHeight + FooterHeight <= FBottom + Tolerance do
      begin
        PrintRow(AContext);
        AContext.Current := AContext.Current + 1;
      end;
    end;
  finally
    FlushColumns;
    AContext.Blank := False;
    AContext.Current := Place;
  end;
end;

procedure TReportEngine.PrintData(ABand: TReportBand);
begin
  var IsRoot := ABand.Parent = nil;
  var Context: TRowContext;
  if IsRoot then
    Context := RootContext(ABand)
  else
  begin
    Context := NewContext(ABand, TableOf(ABand.Table));
    try
      SelectRows(Context, ABand.Link, ABand.Filter, ABand.Sort);
      FindGroups(Context);
    except
      Context.Free;
      raise;
    end;
  end;

  var Before := FContexts;
  try
    if (Context.Rows = nil) and not ABand.PrintIfEmpty and (ABand.MinRows = 0) and not ABand.FillPage then
      Exit;
    if ABand.NewPage and not AtTop then
      NewPage;

    Push(Context);
    { the headers with the first row }
    if not AtTop and (Context.Rows <> nil) then
    begin
      var Needed := BandHeight(ABand);
      for var Child in ABand.Bands do
        if Child.Kind = rbDataHeader then
          Needed := Needed + BandHeight(Child);
      if (Needed > FBottom - FRow + Tolerance) and (Needed <= FBottom - FTop) then
        NewPage;
    end;
    for var Child in ABand.Bands do
      if Child.Kind = rbDataHeader then
        PrintBand(Child);
    Context.HeaderShown := True;

    PrintSpan(Context, 0, 0, High(Context.Rows));
    Context.OpenGroups := 0;
    PrintBlankRows(Context);
    Context.Current := Max(High(Context.Rows), 0);

    for var Child in ABand.Bands do
      if Child.Kind = rbDataFooter then
        PrintBand(Child);
  finally
    Context.HeaderShown := False;
    FContexts := Before;
    if not IsRoot then
      Context.Free;
  end;
end;

procedure TReportEngine.Walk;
begin
  FContexts := nil;
  FRoots.Clear;
  FTotals.Clear;
  FPrinting := nil;
  FDocument.GetPageSize(FPageWidth, FPageHeight);
  StartPage;

  for var Band in FDocument.Bands do
    if Band.Kind = rbData then
      PrintData(Band);
  for var Band in FDocument.Bands do
    if Band.Kind = rbSummary then
    begin
      if Band.NewPage and not AtTop then
        NewPage;
      PrintBand(Band);
    end;
  EndPage;
end;

procedure TReportEngine.DesignBand(ABand: TReportBand);
begin
  var Width := if ABand.Kind = rbBackground then FPageWidth else ColumnWidth(ABand);
  FPage := TReportPage.Create(Width, ABand.Height);
  FPages.Pages.Add(FPage);
  var Image := BuildBand(ABand, Width);
  try
    Emit(Image, 0, 0);
  finally
    Image.Free;
  end;
end;

function TReportEngine.RunDesign(AFonts: TReportFonts): TReportPages;
begin
  FPages := TReportPages.Create(AFonts);
  FDesigning := True;
  try
    FContexts := nil;
    FDocument.GetPageSize(FPageWidth, FPageHeight);
    FDocument.VisitBands(DesignBand);
    Result := FPages;
  except
    FreeAndNil(FPages);
    raise;
  end;
end;

function TReportEngine.Run(AFonts: TReportFonts): TReportPages;
begin
  FPages := TReportPages.Create(AFonts);
  try
    FPages.Title := FDocument.Title;
    FStarted := Now;
    FTotalPages := 0;
    FTotalPagesUsed := False;
    Walk;

    { the count is known at the end: once more with it. A text that became longer may move a row, so until it holds }
    var Attempts := 0;
    while FTotalPagesUsed and (FTotalPages <> FPages.Count) and (Attempts < 3) do
    begin
      FTotalPages := FPages.Count;
      FPages.ClearPages;
      Walk;
      Inc(Attempts);
    end;

    for var Family in FPages.Fonts.Substituted do
      FPages.Warnings.Add(SRes(@SReportFontReplaced, [Family, ReportFallbackFamily]));
    Result := FPages;
  except
    FreeAndNil(FPages);
    raise;
  end;
end;
{$ENDREGION}

var
  ReportingEngineResStrings: array[0..6] of TResStringItem;

initialization
  ReportingEngineResStrings[0].Res := @SReportNoSuchTable; ReportingEngineResStrings[0].Name := 'SReportNoSuchTable';
  ReportingEngineResStrings[1].Res := @SReportNoSuchRange; ReportingEngineResStrings[1].Name := 'SReportNoSuchRange';
  ReportingEngineResStrings[2].Res := @SReportNoRoom; ReportingEngineResStrings[2].Name := 'SReportNoRoom';
  ReportingEngineResStrings[3].Res := @SReportItemError; ReportingEngineResStrings[3].Name := 'SReportItemError';
  ReportingEngineResStrings[4].Res := @SReportFontReplaced; ReportingEngineResStrings[4].Name := 'SReportFontReplaced';
  ReportingEngineResStrings[5].Res := @SReportImageBad; ReportingEngineResStrings[5].Name := 'SReportImageBad';
  ReportingEngineResStrings[6].Res := @SReportNoBarcodes; ReportingEngineResStrings[6].Name := 'SReportNoBarcodes';
  RegisterLangStrings('Reporting.Engine', ReportingEngineResStrings);

finalization
  UnregisterLangStrings(ReportingEngineResStrings);

end.
