/// <summary>
///   xlsx form report engine — fills data into the placeholders of a user-made form (.xlsx), and grows band rows
///   by the number of data items.
/// </summary>
/// <remarks>
///   <para>Syntax: <c>{{name}}</c> and <c>{{a.b}}</c> are values. The rows between the row containing
///   <c>{{#list}}</c> and the row containing <c>{{/list}}</c> form a band, repeated for each list item (a band may
///   contain bands). The two marker rows are removed from the result.
///   <c>{{_no}}</c> is the sequence number of the innermost band (from 1), and <c>{{.}}</c> is the item itself of a
///   list of strings or numbers.</para>
///   <para>Conditional section: if the value of <c>{{#name}}</c> is not a list, an object is expanded once (with
///   the names inside it), a true scalar once, and false (false, 0, empty string, absent) zero times.
///   <c>{{^name}}</c> … <c>{{/name}}</c> is the reverse: expanded once only when the value is false or an empty
///   list.</para>
///   <para>Pictures: if a whole cell is <c>{{img:name}}</c>, the cell is emptied (formatting kept) and the picture
///   of that value is placed inside the cell (the merged area if merged), centered with the aspect ratio kept.
///   The value may be binary (BLOB field), a data: URI or a file path; PNG, JPEG, GIF and BMP are recognized.
///   A picture that cannot be read leaves an empty cell. The same picture shares one part.</para>
///   <para>A value is looked up in the items of the innermost band first, then outward, and finally in the root.
///   If the whole cell is one placeholder, it is put in with the value's type (number, boolean, date); mixed with
///   text, it is put in as text. When an ISO date string (yyyy-mm-dd, yyyy-mm-ddThh:nn:ss) comes to a
///   date-formatted cell, it is put in as a date.</para>
///   <para>All worksheets are processed in tab order. Formulas, merges, conditional formatting, data validation,
///   print areas and defined names, auto filters, tables, chart ranges, picture positions and pivot sources
///   follow the grown rows. Formulas are recalculated when Excel opens the file.</para>
///   <para>Row references in formulas: one pointing within the same band item points to that item's row; a range
///   pointing into a band from outside it is extended from the first item to the last. A relative reference inside
///   a band pointing to a row above the band moves down with each item as in Excel fill (running total =E2+D3),
///   and an absolute reference to the first row inside the band ($C$3) stays fixed on the first item.</para>
///   <para>Comments and their boxes move with their cells, and comments of cells inside a band are copied per
///   item. Threaded comments are placed only on the first item.</para>
///   Warning: a band with no data remains as one hidden empty row — so that formulas such as SUM that pointed to
///   the band do not become #REF!.
/// </remarks>
unit Data.Excel.XLReport.Engine;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  System.Decimals,
  System.Json,
  Data.Excel.XLReport.Types;
{$ENDREGION}

resourcestring
  SXLRTemplateOpen = '서식 파일을 열 수 없습니다: %s (%s)';
  SXLRBandUnclosed = '밴드가 닫히지 않았습니다: {{#%s}} (%s 시트 %d행)';
  SXLRBandMismatch = '밴드 짝이 맞지 않습니다: {{/%s}} (%s 시트 %d행)';
  SXLRTooManyRows = '결과가 시트의 최대 행 수를 넘습니다: %s 시트';
  SXLRSaveFailed = '결과 파일을 쓸 수 없습니다: %s (%s)';

type
  TXLValueKind = (xvNull, xvBool, xvInt, xvFloat, xvStr, xvDate, xvBytes, xvDecimal);

  /// <summary>One value to go into a placeholder.</summary>
  TXLValue = record
    Kind: TXLValueKind;
    /// <summary>The xvInt value, or 0/1 of xvBool.</summary>
    Int: Int64;
    /// <summary>The xvFloat value, or the TDateTime of xvDate.</summary>
    Num: Double;
    /// <summary>The xvStr value, or the number of xvDecimal (the decimal point is a dot).</summary>
    Str: string;
    /// <summary>The xvBytes value — the picture file content to put into a picture placeholder ({{img:name}}).</summary>
    Bytes: TBytes;
    class function Null: TXLValue; static;
    class function FromStr(const AValue: string): TXLValue; static;
    class function FromInt(AValue: Int64): TXLValue; static;
    class function FromFloat(AValue: Double): TXLValue; static;
    /// <summary>A decimal number. xvFloat if it has 15 or fewer significant digits, otherwise xvDecimal.</summary>
    /// <remarks>An Excel numeric cell is a Double and shows only up to 15 digits. A longer number is written into
    /// a text cell to keep its digits.</remarks>
    class function FromDecimal(const AValue: TDecimal): TXLValue; static;
    class function FromBool(AValue: Boolean): TXLValue; static;
    class function FromDate(AValue: TDateTime): TXLValue; static;
    class function FromBytes(const AValue: TBytes): TXLValue; static;
  end;

  IXLList = interface;

  /// <summary>A place to look values up — the root data, or one band item.</summary>
  IXLScope = interface
    ['{0C6E3F0A-5B1D-4C6B-9A57-2E1C8F4B7D21}']
    /// <summary>The value. False if this place has no such name (the search continues in the outer place).</summary>
    function TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
    /// <summary>The band list (a single object is a list of one item). False if this place has no such name or it is
/// a scalar.</summary>
    function TryGetList(const APath: string; out AList: IXLList): Boolean;
  end;

  /// <summary>The band list — traversed once from the front.</summary>
  IXLList = interface
    ['{9A4D2B6E-1F3C-4E8A-B7D5-6C0E2A9F1B34}']
    /// <summary>Moves to the next item (the first item on the first call). False if there is none.</summary>
    function MoveNext: Boolean;
    /// <summary>The current item.</summary>
    function Current: IXLScope;
    /// <summary>Called once after the traversal (even if an exception occurs) — restores the dataset
/// position.</summary>
    procedure Finish;
  end;

  TXLBandFields = TPair<string, TArray<string>>;

  /// <summary>Form report engine.</summary>
  TXLReportEngine = class
  public
    /// <summary>Fills the form with the data of ARoot and writes to AOutputPath. The output may be the same path as
/// the form.</summary>
    /// <exception cref="EXLReportException">When the form cannot be opened (xreTemplateOpenFailed), band pairs are
    ///   wrong (xreTemplateSyntax), or the result cannot be written (xreOutputSaveFailed).</exception>
    /// <remarks>Warning: everything is written to a temporary file and then swapped in — even on failure the old
    /// output file does not remain half written.</remarks>
    class procedure Generate(const ATemplatePath, AOutputPath: string; const ARoot: IXLScope); static;
    /// <summary>The placeholders of the form — names outside bands (AFields) and names per top-level band (ABands). In
/// order of appearance, without duplicates.</summary>
    /// <remarks>Names of inner bands inside a band are not listed separately in ABands. <c>_no</c> and <c>.</c> are
    /// excluded.</remarks>
    class procedure Scan(const ATemplatePath: string; out AFields: TArray<string>;
      out ABands: TArray<TXLBandFields>); static;
  end;

/// <summary>A JSON object as a value place. The caller holds the object, and it must stay alive until generation
/// is finished.</summary>
function XLJsonScope(AObj: TJsonObject): IXLScope;
/// <summary>A dataset as a band list. Traverses from the start to the end and returns to the original position
/// afterwards.</summary>
/// <remarks>
///   Warning: a master that has detail datasets does not get DisableControls called — calling it would stop the
///   master-detail link, so the inner band would always receive only the first master's details.
/// </remarks>
function XLDataSetList(ADataSet: TDataSet): IXLList;
/// <summary>The field value by its type (integer, real, boolean, date, binary, string; null is xvNull).</summary>
function XLFieldValue(AField: TField): TXLValue;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.Generics.Defaults,
  System.ImageFiles,
  System.Zip,
  System.Hash.Crypto,
  System.Hash.IO,
  System.NetEncoding,
  Winapi.Windows,
  Data.Excel.Xlsx.Xml,
  Data.Excel.Xlsx.Book,
  Data.Excel.Xlsx.Widths,
  System.Lang;
{$ENDREGION}

const
  MAX_ROW = 1048576;
  MAX_COL = 16384;
  // 엑셀은 숫자 셀을 열 때 유효 숫자 15자리 뒤를 0 으로 바꿔 보여 준다.
  MAX_CELL_DIGITS = 15;

{$REGION 'TXLValue'}

class function TXLValue.Null: TXLValue;
begin
  Result := Default(TXLValue);
end;

class function TXLValue.FromStr(const AValue: string): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvStr;
  Result.Str := AValue;
end;

class function TXLValue.FromInt(AValue: Int64): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvInt;
  Result.Int := AValue;
end;

class function TXLValue.FromFloat(AValue: Double): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvFloat;
  Result.Num := AValue;
end;

class function TXLValue.FromDecimal(const AValue: TDecimal): TXLValue;
begin
  if AValue.SignificantDigits <= MAX_CELL_DIGITS then
  begin
    Exit(FromFloat(AValue.ToDouble));
  end;

  Result := Default(TXLValue);
  Result.Kind := xvDecimal;
  Result.Str := AValue.ToString;
end;

class function TXLValue.FromBool(AValue: Boolean): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvBool;
  Result.Int := Ord(AValue);
end;

class function TXLValue.FromDate(AValue: TDateTime): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvDate;
  Result.Num := AValue;
end;

class function TXLValue.FromBytes(const AValue: TBytes): TXLValue;
begin
  Result := Default(TXLValue);
  Result.Kind := xvBytes;
  Result.Bytes := AValue;
end;

{$ENDREGION}

{$REGION '데이터 자리'}

type
  TJsonScope = class(TInterfacedObject, IXLScope)
  strict private
    FObj: TJsonObject;
  public
    constructor Create(AObj: TJsonObject);
    function TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
    function TryGetList(const APath: string; out AList: IXLList): Boolean;
  end;

  TItemScope = class(TInterfacedObject, IXLScope)
  strict private
    FValue: TXLValue;
  public
    constructor Create(const AValue: TXLValue);
    function TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
    function TryGetList(const APath: string; out AList: IXLList): Boolean;
  end;

  TJsonList = class(TInterfacedObject, IXLList)
  strict private
    FArr: TJsonArray;
    FIndex: Integer;
  public
    constructor Create(AArr: TJsonArray);
    function MoveNext: Boolean;
    function Current: IXLScope;
    procedure Finish;
  end;

  /// <summary>항목 하나짜리 목록 — 조건 구간과 객체 하나를 밴드로 펼칠 때.</summary>
  TOnceList = class(TInterfacedObject, IXLList)
  strict private
    FScope: IXLScope;
    FDone: Boolean;
  public
    constructor Create(const AScope: IXLScope);
    function MoveNext: Boolean;
    function Current: IXLScope;
    procedure Finish;
  end;

  TDataSetScope = class(TInterfacedObject, IXLScope)
  strict private
    FDataSet: TDataSet;
  public
    constructor Create(ADataSet: TDataSet);
    function TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
    function TryGetList(const APath: string; out AList: IXLList): Boolean;
  end;

  TDataSetList = class(TInterfacedObject, IXLList)
  strict private
    FDataSet: TDataSet;
    FStarted: Boolean;
    FDisabled: Boolean;
    FBookmark: TBookmark;
    FScope: IXLScope;
  public
    constructor Create(ADataSet: TDataSet);
    function MoveNext: Boolean;
    function Current: IXLScope;
    procedure Finish;
  end;

// 이름 그대로를 먼저, 없으면 점으로 나눈 경로를 따라 객체를 내려간다.
function JsonFindItem(AObj: TJsonObject; const APath: string; out AItem: PJsonDataValue): Boolean;
begin
  AItem := nil;
  var LIndex := AObj.IndexOf(APath);
  if LIndex >= 0 then
  begin
    AItem := AObj.Items[LIndex];
    Exit(True);
  end;

  if Pos('.', APath) = 0 then
  begin
    Exit(False);
  end;

  var LParts := APath.Split(['.']);
  var LObj := AObj;
  for var I := 0 to High(LParts) do
  begin
    LIndex := LObj.IndexOf(LParts[I]);
    if LIndex < 0 then
    begin
      Exit(False);
    end;

    AItem := LObj.Items[LIndex];
    if I < High(LParts) then
    begin
      if (AItem.Typ <> jdtObject) or (AItem.ObjectValue = nil) then
      begin
        Exit(False);
      end;

      LObj := AItem.ObjectValue;
    end;
  end;

  Result := True;
end;

// 홑값이면 True. 배열·객체는 값이 아니다.
function JsonItemValue(AItem: PJsonDataValue; out AValue: TXLValue): Boolean;
begin
  AValue := TXLValue.Null;
  if AItem.IsNull then
  begin
    Exit(True);
  end;

  Result := True;
  case AItem.Typ of
    jdtString:
      AValue := TXLValue.FromStr(AItem.Value);
    jdtInt, jdtLong:
      AValue := TXLValue.FromInt(AItem.LongValue);
    jdtULong:
      AValue := TXLValue.FromDecimal(AItem.ULongValue);
    jdtFloat:
      AValue := TXLValue.FromFloat(AItem.FloatValue);
    jdtBool:
      AValue := TXLValue.FromBool(AItem.BoolValue);
    jdtDateTime, jdtUtcDateTime:
      AValue := TXLValue.FromDate(AItem.DateTimeValue);
  else
    Result := False;
  end;
end;

constructor TJsonScope.Create(AObj: TJsonObject);
begin
  inherited Create;
  FObj := AObj;
end;

function TJsonScope.TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
begin
  AValue := TXLValue.Null;
  var LItem: PJsonDataValue;
  if (FObj = nil) or not JsonFindItem(FObj, APath, LItem) then
  begin
    Exit(False);
  end;

  Result := JsonItemValue(LItem, AValue);
end;

function TJsonScope.TryGetList(const APath: string; out AList: IXLList): Boolean;
begin
  AList := nil;
  var LItem: PJsonDataValue;
  if (FObj = nil) or not JsonFindItem(FObj, APath, LItem) or LItem.IsNull then
  begin
    Exit(False);
  end;

  if (LItem.Typ = jdtObject) and (LItem.ObjectValue <> nil) then
  begin
    AList := TOnceList.Create(TJsonScope.Create(LItem.ObjectValue));
    Exit(True);
  end;

  if LItem.Typ <> jdtArray then
  begin
    Exit(False);
  end;

  AList := TJsonList.Create(LItem.ArrayValue);
  Result := True;
end;

constructor TItemScope.Create(const AValue: TXLValue);
begin
  inherited Create;
  FValue := AValue;
end;

function TItemScope.TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
begin
  AValue := FValue;
  Result := APath = '.';
end;

function TItemScope.TryGetList(const APath: string; out AList: IXLList): Boolean;
begin
  AList := nil;
  Result := False;
end;

constructor TJsonList.Create(AArr: TJsonArray);
begin
  inherited Create;
  FArr := AArr;
  FIndex := -1;
end;

function TJsonList.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := (FArr <> nil) and (FIndex < FArr.Count);
end;

function TJsonList.Current: IXLScope;
begin
  var LItem := FArr.Items[FIndex];
  if (LItem.Typ = jdtObject) and (LItem.ObjectValue <> nil) then
  begin
    Exit(TJsonScope.Create(LItem.ObjectValue));
  end;

  var LValue: TXLValue;
  if not JsonItemValue(LItem, LValue) then
  begin
    LValue := TXLValue.Null;
  end;

  Result := TItemScope.Create(LValue);
end;

procedure TJsonList.Finish;
begin
end;

constructor TOnceList.Create(const AScope: IXLScope);
begin
  inherited Create;
  FScope := AScope;
end;

function TOnceList.MoveNext: Boolean;
begin
  Result := not FDone;
  FDone := True;
end;

function TOnceList.Current: IXLScope;
begin
  Result := FScope;
end;

procedure TOnceList.Finish;
begin
end;

function XLFieldValue(AField: TField): TXLValue;
begin
  if AField.IsNull then
  begin
    Exit(TXLValue.Null);
  end;

  case AField.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc, ftShortint, ftByte, ftLongWord, ftLargeint:
      Result := TXLValue.FromInt(AField.AsLargeInt);
    ftCurrency, ftBCD, ftFMTBcd:
      Result := TXLValue.FromDecimal(AField.AsDecimal);
    ftFloat, ftExtended, ftSingle:
      Result := TXLValue.FromFloat(AField.AsFloat);
    ftBoolean:
      Result := TXLValue.FromBool(AField.AsBoolean);
    ftDate, ftTime, ftDateTime, ftTimeStamp, ftTimeStampOffset, ftOraTimeStamp:
      Result := TXLValue.FromDate(AField.AsDateTime);
    ftBlob, ftGraphic, ftBytes, ftVarBytes, ftOraBlob, ftTypedBinary:
      Result := TXLValue.FromBytes(AField.AsBytes);
  else
    Result := TXLValue.FromStr(AField.AsString);
  end;
end;

constructor TDataSetScope.Create(ADataSet: TDataSet);
begin
  inherited Create;
  FDataSet := ADataSet;
end;

function TDataSetScope.TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
begin
  AValue := TXLValue.Null;
  var LField := FDataSet.FindField(APath);
  if (LField = nil) or (LField is TDataSetField) then
  begin
    Exit(False);
  end;

  AValue := XLFieldValue(LField);
  Result := True;
end;

function TDataSetScope.TryGetList(const APath: string; out AList: IXLList): Boolean;
begin
  AList := nil;
  var LField := FDataSet.FindField(APath);
  { 중첩 행을 내주는 데이터셋이 없는 필드(NestedDataSet = nil)는 목록이 아니다 }
  if not (LField is TDataSetField) or (TDataSetField(LField).NestedDataSet = nil) then
  begin
    Exit(False);
  end;

  AList := TDataSetList.Create(TDataSetField(LField).NestedDataSet);
  Result := True;
end;

constructor TDataSetList.Create(ADataSet: TDataSet);
begin
  inherited Create;
  FDataSet := ADataSet;
  FScope := TDataSetScope.Create(ADataSet);
end;

function TDataSetList.MoveNext: Boolean;
begin
  if not FStarted then
  begin
    FStarted := True;
    FBookmark := FDataSet.Bookmark;
    var LDetails := TList<TDataSet>.Create;
    try
      FDataSet.GetDetailDataSets(LDetails);
      FDisabled := LDetails.Count = 0;
    finally
      LDetails.Free;
    end;

    if FDisabled then
    begin
      FDataSet.DisableControls;
    end;

    FDataSet.First;
  end
  else
  begin
    FDataSet.Next;
  end;

  Result := not FDataSet.Eof;
end;

function TDataSetList.Current: IXLScope;
begin
  Result := FScope;
end;

procedure TDataSetList.Finish;
begin
  if not FStarted then
  begin
    Exit;
  end;

  FStarted := False;
  try
    if (Length(FBookmark) > 0) and FDataSet.Active and FDataSet.BookmarkValid(FBookmark) then
    begin
      FDataSet.Bookmark := FBookmark;
    end;
  finally
    if FDisabled then
    begin
      FDataSet.EnableControls;
    end;
  end;
end;

function XLJsonScope(AObj: TJsonObject): IXLScope;
begin
  Result := TJsonScope.Create(AObj);
end;

function XLDataSetList(ADataSet: TDataSet): IXLList;
begin
  Result := TDataSetList.Create(ADataSet);
end;

{$ENDREGION}

{$REGION '글자·속성 도우미'}

function Utf8Of(const AText: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AText);
end;

function TextOf(const AData: TBytes; AStart, AEnd: Integer): string;
begin
  if AEnd <= AStart then
  begin
    Exit('');
  end;

  Result := TEncoding.UTF8.GetString(AData, AStart, AEnd - AStart);
end;

function IsXmlSpace(C: Char): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

// 시작 태그(<x a="1">) 또는 속성 원문( a="1")에서 속성을 찾는다. 위치는 1부터:
// AFrom 은 앞 공백, AValStart·AValEnd 는 따옴표 안쪽 [시작, 끝).
function FindAttr(const S, AName: string; out AFrom, AValStart, AValEnd: Integer): Boolean;
begin
  AFrom := 0;
  AValStart := 0;
  AValEnd := 0;
  var N := Length(S);
  var I := 1;
  if (N > 0) and (S[1] = '<') then
  begin
    while (I <= N) and not IsXmlSpace(S[I]) and (S[I] <> '>') and (S[I] <> '/') do
    begin
      Inc(I);
    end;
  end;

  while I <= N do
  begin
    var LWs := I;
    while (I <= N) and IsXmlSpace(S[I]) do
    begin
      Inc(I);
    end;

    if (I > N) or (S[I] = '>') or (S[I] = '/') then
    begin
      Exit(False);
    end;

    var LNameStart := I;
    while (I <= N) and not IsXmlSpace(S[I]) and (S[I] <> '=') and (S[I] <> '>') do
    begin
      Inc(I);
    end;

    var LName := Copy(S, LNameStart, I - LNameStart);
    while (I <= N) and IsXmlSpace(S[I]) do
    begin
      Inc(I);
    end;

    if (I > N) or (S[I] <> '=') then
    begin
      Exit(False);
    end;

    Inc(I);
    while (I <= N) and IsXmlSpace(S[I]) do
    begin
      Inc(I);
    end;

    if (I > N) or ((S[I] <> '"') and (S[I] <> '''')) then
    begin
      Exit(False);
    end;

    var LQuote := S[I];
    Inc(I);
    var LValStart := I;
    while (I <= N) and (S[I] <> LQuote) do
    begin
      Inc(I);
    end;

    if LName = AName then
    begin
      AFrom := LWs;
      AValStart := LValStart;
      AValEnd := I;
      Exit(True);
    end;

    Inc(I);
  end;

  Result := False;
end;

// 속성 값을 바꾼다. 없으면 태그 끝(또는 속성 원문 끝)에 더한다.
function SetAttr(const S, AName, AValue: string): string;
begin
  var LFrom, LStart, LEnd: Integer;
  if FindAttr(S, AName, LFrom, LStart, LEnd) then
  begin
    Exit(Copy(S, 1, LStart - 1) + XmlEscape(AValue, True) + Copy(S, LEnd, MaxInt));
  end;

  var LAdd := ' ' + AName + '="' + XmlEscape(AValue, True) + '"';
  if (S <> '') and (S[1] = '<') then
  begin
    var LCut := Length(S);
    if S.EndsWith('/>') then
    begin
      LCut := Length(S) - 1;
    end;

    Exit(Copy(S, 1, LCut - 1) + LAdd + Copy(S, LCut, MaxInt));
  end;

  Result := S + LAdd;
end;

function RemoveAttr(const S, AName: string): string;
begin
  var LFrom, LStart, LEnd: Integer;
  if not FindAttr(S, AName, LFrom, LStart, LEnd) then
  begin
    Exit(S);
  end;

  Result := Copy(S, 1, LFrom - 1) + Copy(S, LEnd + 1, MaxInt);
end;

function AttrValue(const S, AName: string): string;
begin
  var LFrom, LStart, LEnd: Integer;
  if not FindAttr(S, AName, LFrom, LStart, LEnd) then
  begin
    Exit('');
  end;

  Result := XmlUnescape(Copy(S, LStart, LEnd - LStart));
end;

function ColLetters(ACol: Integer): string;
begin
  Result := '';
  while ACol > 0 do
  begin
    var LRem := (ACol - 1) mod 26;
    Result := Char(Ord('A') + LRem) + Result;
    ACol := (ACol - 1) div 26;
  end;
end;

function ClampRow(ARow: Integer): Integer; inline;
begin
  Result := Max(1, Min(ARow, MAX_ROW));
end;

{$ENDREGION}

{$REGION '바이트 고치기'}

type
  TEdit = record
    S: Integer;
    E: Integer;
    Data: TBytes;
  end;

  TEdits = class(TList<TEdit>)
  public
    procedure Put(AStart, AEnd: Integer; const AText: string); overload;
    procedure Put(AStart, AEnd: Integer; const AData: TBytes); overload;
    function Apply(const AData: TBytes): TBytes;
  end;

procedure TEdits.Put(AStart, AEnd: Integer; const AText: string);
begin
  Put(AStart, AEnd, Utf8Of(AText));
end;

procedure TEdits.Put(AStart, AEnd: Integer; const AData: TBytes);
begin
  var LEdit: TEdit;
  LEdit.S := AStart;
  LEdit.E := AEnd;
  LEdit.Data := AData;
  Add(LEdit);
end;

// 주의: 고칠 자리끼리 겹치지 않는다고 본다 — 판독기를 한 번 훑으며 앞에서부터 모으므로 그렇다.
function TEdits.Apply(const AData: TBytes): TBytes;
begin
  if Count = 0 then
  begin
    Exit(AData);
  end;

  var LOut := TBytesStream.Create;
  try
    var LPos := 0;
    for var LEdit in Self do
    begin
      if LEdit.S > LPos then
      begin
        LOut.WriteBuffer(AData[LPos], LEdit.S - LPos);
      end;

      if Length(LEdit.Data) > 0 then
      begin
        LOut.WriteBuffer(LEdit.Data[0], Length(LEdit.Data));
      end;

      LPos := Max(LPos, LEdit.E);
    end;

    if LPos < Length(AData) then
    begin
      LOut.WriteBuffer(AData[LPos], Length(AData) - LPos);
    end;

    Result := Copy(LOut.Bytes, 0, LOut.Size);
  finally
    LOut.Free;
  end;
end;

{$ENDREGION}

{$REGION '수식 참조'}

type
  /// <summary>참조 하나를 바꾼다. 행만(3:5)이면 ACol=0, 열만(A:C)이면 ARow=0.</summary>
  TRefMapProc = reference to procedure(const ASheet: string; AHasSheet: Boolean; var ARow: Integer; ARowAbs: Boolean;
    var ACol: Integer; AColAbs: Boolean; AIsEnd: Boolean);

  TRefKind = (rkNone, rkCell, rkRow, rkCol);

  TRefPart = record
    Kind: TRefKind;
    Col: Integer;
    Row: Integer;
    ColAbs: Boolean;
    RowAbs: Boolean;
  end;

function IsWordChar(C: Char): Boolean; inline;
begin
  Result := CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '$', '\', '?']) or (Ord(C) > 127);
end;

// [$]열[$]행 · [$]행 · [$]열 꼴인가.
function ParseRefWord(const W: string; out P: TRefPart): Boolean;
begin
  P := Default(TRefPart);
  var N := Length(W);
  var I := 1;
  var LFirstAbs := (I <= N) and (W[I] = '$');
  if LFirstAbs then
  begin
    Inc(I);
  end;

  var LLetters := 0;
  var LCol := 0;
  while (I <= N) and CharInSet(W[I], ['A'..'Z', 'a'..'z']) do
  begin
    if LLetters < 4 then
    begin
      LCol := LCol * 26 + (Ord(UpCase(W[I])) - Ord('A') + 1);
    end;

    Inc(LLetters);
    Inc(I);
  end;

  var LSecondAbs := (I <= N) and (W[I] = '$');
  if LSecondAbs then
  begin
    Inc(I);
  end;

  var LDigits := 0;
  var LRow: Int64 := 0;
  while (I <= N) and CharInSet(W[I], ['0'..'9']) do
  begin
    if LDigits < 9 then
    begin
      LRow := LRow * 10 + (Ord(W[I]) - Ord('0'));
    end;

    Inc(LDigits);
    Inc(I);
  end;

  if I <= N then
  begin
    Exit(False);
  end;

  if (LLetters > 0) and (LDigits > 0) then
  begin
    if (LLetters > 3) or (LCol > MAX_COL) or (LRow < 1) or (LRow > MAX_ROW) then
    begin
      Exit(False);
    end;

    P.Kind := rkCell;
    P.Col := LCol;
    P.Row := LRow;
    P.ColAbs := LFirstAbs;
    P.RowAbs := LSecondAbs;
    Exit(True);
  end;

  if (LLetters = 0) and (LDigits > 0) and not (LFirstAbs and LSecondAbs) then
  begin
    if (LRow < 1) or (LRow > MAX_ROW) then
    begin
      Exit(False);
    end;

    P.Kind := rkRow;
    P.Row := LRow;
    P.RowAbs := LFirstAbs or LSecondAbs;
    Exit(True);
  end;

  if (LLetters > 0) and (LDigits = 0) and not LSecondAbs then
  begin
    if (LLetters > 3) or (LCol > MAX_COL) then
    begin
      Exit(False);
    end;

    P.Kind := rkCol;
    P.Col := LCol;
    P.ColAbs := LFirstAbs;
    Exit(True);
  end;

  Result := False;
end;

function FormatRefPart(const P: TRefPart): string;
begin
  Result := '';
  if P.Kind in [rkCell, rkCol] then
  begin
    if P.ColAbs then
    begin
      Result := '$';
    end;

    Result := Result + ColLetters(P.Col);
  end;

  if P.Kind in [rkCell, rkRow] then
  begin
    if P.RowAbs then
    begin
      Result := Result + '$';
    end;

    Result := Result + IntToStr(P.Row);
  end;
end;

/// 수식 글자의 셀·행·열 참조를 AMap 으로 바꾼다. 글자 상수·함수 이름·구조적 참조·외부 통합 문서 참조는 건드리지 않는다.
/// ASpread 면 셀 하나짜리 참조를 같은 셀의 범위(A1:A1)로 보고 옮겨, 두 끝이 달라지면 범위로 쓴다.
function TransformFormula(const AText: string; const AMap: TRefMapProc; ASpread: Boolean = False): string;

  procedure MapPart(var P: TRefPart; const ASheet: string; AHasSheet, AIsEnd: Boolean);
  begin
    var LRow := 0;
    var LCol := 0;
    if P.Kind in [rkCell, rkRow] then
    begin
      LRow := P.Row;
    end;

    if P.Kind in [rkCell, rkCol] then
    begin
      LCol := P.Col;
    end;

    AMap(ASheet, AHasSheet, LRow, P.RowAbs, LCol, P.ColAbs, AIsEnd);
    if P.Kind in [rkCell, rkRow] then
    begin
      P.Row := ClampRow(LRow);
    end;

    if P.Kind in [rkCell, rkCol] then
    begin
      P.Col := Max(1, Min(LCol, MAX_COL));
    end;
  end;

begin
  var SB := TStringBuilder.Create(Length(AText) + 16);
  try
    var N := Length(AText);
    var I := 1;
    var LSheet := '';
    var LHasSheet := False;
    var LExternal := False;
    while I <= N do
    begin
      var C := AText[I];
      if C = '"' then
      begin
        var J := I + 1;
        while J <= N do
        begin
          if AText[J] = '"' then
          begin
            if (J < N) and (AText[J + 1] = '"') then
            begin
              Inc(J, 2);
              Continue;
            end;

            Break;
          end;

          Inc(J);
        end;

        SB.Append(Copy(AText, I, J - I + 1));
        I := J + 1;
        LHasSheet := False;
        LExternal := False;
        Continue;
      end;

      if C = '[' then
      begin
        var LDepth := 0;
        var J := I;
        while J <= N do
        begin
          if AText[J] = '[' then
          begin
            Inc(LDepth);
          end
          else
          begin
            if AText[J] = ']' then
            begin
              Dec(LDepth);
            end;
          end;

          Inc(J);
          if LDepth = 0 then
          begin
            Break;
          end;
        end;

        SB.Append(Copy(AText, I, J - I));
        I := J;
        LExternal := True;
        Continue;
      end;

      if C = '''' then
      begin
        var J := I + 1;
        var LName := '';
        while J <= N do
        begin
          if AText[J] = '''' then
          begin
            if (J < N) and (AText[J + 1] = '''') then
            begin
              LName := LName + '''';
              Inc(J, 2);
              Continue;
            end;

            Break;
          end;

          LName := LName + AText[J];
          Inc(J);
        end;

        if (J < N) and (AText[J + 1] = '!') then
        begin
          SB.Append(Copy(AText, I, J - I + 2));
          LSheet := LName;
          LHasSheet := True;
          LExternal := LExternal or LName.StartsWith('[');
          I := J + 2;
          Continue;
        end;

        SB.Append(Copy(AText, I, J - I + 1));
        I := J + 1;
        LHasSheet := False;
        LExternal := False;
        Continue;
      end;

      if IsWordChar(C) then
      begin
        var J := I;
        while (J <= N) and IsWordChar(AText[J]) do
        begin
          Inc(J);
        end;

        var W := Copy(AText, I, J - I);
        var LNext := #0;
        if J <= N then
        begin
          LNext := AText[J];
        end;

        if LNext = '!' then
        begin
          SB.Append(W).Append('!');
          LSheet := W;
          LHasSheet := True;
          I := J + 1;
          Continue;
        end;

        var P1: TRefPart;
        if (LNext <> '(') and (LNext <> '[') and ParseRefWord(W, P1) then
        begin
          if LNext = ':' then
          begin
            var K := J + 1;
            while (K <= N) and IsWordChar(AText[K]) do
            begin
              Inc(K);
            end;

            var W2 := Copy(AText, J + 1, K - J - 1);
            var LNext2 := #0;
            if K <= N then
            begin
              LNext2 := AText[K];
            end;

            var P2: TRefPart;
            if (LNext2 <> '(') and (LNext2 <> '!') and (LNext2 <> '[') and ParseRefWord(W2, P2) and
              (P2.Kind = P1.Kind) then
            begin
              if not LExternal then
              begin
                MapPart(P1, LSheet, LHasSheet, False);
                MapPart(P2, LSheet, LHasSheet, True);
              end;

              SB.Append(FormatRefPart(P1)).Append(':').Append(FormatRefPart(P2));
              I := K;
              LHasSheet := False;
              LExternal := False;
              Continue;
            end;
          end;

          if P1.Kind = rkCell then
          begin
            if ASpread and not LExternal then
            begin
              var P2 := P1;
              MapPart(P1, LSheet, LHasSheet, False);
              MapPart(P2, LSheet, LHasSheet, True);
              SB.Append(FormatRefPart(P1));
              if P2.Row <> P1.Row then
              begin
                SB.Append(':').Append(FormatRefPart(P2));
              end;

              I := J;
              LHasSheet := False;
              LExternal := False;
              Continue;
            end;

            if not LExternal then
            begin
              MapPart(P1, LSheet, LHasSheet, False);
            end;

            SB.Append(FormatRefPart(P1));
            I := J;
            LHasSheet := False;
            LExternal := False;
            Continue;
          end;
        end;

        SB.Append(W);
        I := J;
        LHasSheet := False;
        LExternal := False;
        Continue;
      end;

      SB.Append(C);
      Inc(I);
      LHasSheet := False;
      LExternal := False;
    end;

    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

// 공유 수식의 주인 글자를 자식 자리로 옮긴다(상대 참조만).
function ShiftFormula(const AText: string; ADRow, ADCol: Integer): string;
begin
  Result := TransformFormula(AText,
    procedure(const ASheet: string; AHasSheet: Boolean; var ARow: Integer; ARowAbs: Boolean; var ACol: Integer;
      AColAbs: Boolean; AIsEnd: Boolean)
    begin
      if (ARow > 0) and not ARowAbs then
      begin
        ARow := ARow + ADRow;
      end;

      if (ACol > 0) and not AColAbs then
      begin
        ACol := ACol + ADCol;
      end;
    end);
end;

{$ENDREGION}

{$REGION '서식 모형'}

type
  TSeg = record
    IsField: Boolean;
    Text: string;
  end;

  /// <summary>서식 있는 글자의 조각 — 원문 그대로이거나, 자리표시자를 채울 &lt;t&gt; 의 글자.</summary>
  TRichPart = record
    IsText: Boolean;
    Raw: string;
    Segs: TArray<TSeg>;
  end;

  TCellKind = (ckRaw, ckText, ckFormula);

  TTplCell = record
    Col: Integer;
    Kind: TCellKind;
    /// <summary>ckRaw: r 값 앞뒤의 원본 바이트. r 이 없던 셀은 Head 가 셀 전체, HasRef 거짓.</summary>
    Head: TBytes;
    Tail: TBytes;
    HasRef: Boolean;
    /// <summary>ckText·ckFormula: &lt;c&gt; 속성 원문에서 r·t 를 뺀 것.</summary>
    Attrs: string;
    Style: Integer;
    Segs: TArray<TSeg>;
    Whole: Boolean;
    Rich: TArray<TRichPart>;
    Formula: string;
    FAttrs: string;
    IsArray: Boolean;
    ArrayRef: string;
    /// <summary>글자가 {{#이름}} 이면 1, {{^이름}} 이면 2, {{/이름}} 이면 -1.</summary>
    Marker: Integer;
    MarkerName: string;
  end;

  /// <summary>공유 수식의 주인 — 자식은 이 글자를 자기 자리로 옮겨 쓴다.</summary>
  TSharedFormula = record
    Formula: string;
    Row: Integer;
    Col: Integer;
  end;

  TTplRow = class
  public
    Row: Integer;
    /// <summary>&lt;row&gt; 속성 원문에서 r 을 뺀 것.</summary>
    Attrs: string;
    Cells: TArray<TTplCell>;
    /// <summary>1 = {{#..}}, 2 = {{^..}}, -1 = {{/..}}, 0 = 보통 행.</summary>
    Marker: Integer;
    MarkerName: string;
    HasText: Boolean;
    HasFormula: Boolean;
  end;

  TBand = class;
  TInst = class;

  TItemKind = (ikRow, ikGap, ikBand);

  TItem = record
    Kind: TItemKind;
    Tpl: Integer;
    Span: Integer;
    Row: TTplRow;
    Band: TBand;
  end;

  /// <summary>행·빈 행 묶음·밴드가 행 순서로 늘어선 것(시트 전체, 또는 밴드의 몸통).</summary>
  TBlock = class
  public
    Items: TArray<TItem>;
    /// <summary>이 행을 덮는 항목의 자리. 없으면 -1.</summary>
    function Find(ARow: Integer): Integer;
  end;

  TBand = class
  public
    Name: string;
    /// <summary>{{^이름}} — 값이 거짓·빈 목록일 때만 한 번 펼친다.</summary>
    Inverted: Boolean;
    OpenRow: Integer;
    CloseRow: Integer;
    Body: TBlock;
    Parent: TBand;
    /// <summary>생성 중 만든 이 밴드의 모든 항목(바깥 밴드의 모든 항목에 걸쳐, 만든 순서).</summary>
    AllInsts: TList<TInst>;
    constructor Create;
    destructor Destroy; override;
  end;

  TRun = record
    Insts: TArray<TInst>;
    FirstOut: Integer;
    LastOut: Integer;
  end;

  /// <summary>블록을 한 번 펼친 것 — 시트 뿌리, 또는 밴드 항목 하나.</summary>
  TInst = class
  public
    Band: TBand;
    Parent: TInst;
    /// <summary>블록 항목마다: 행·빈 행 묶음은 결과 행 번호, 밴드는 Runs 의 자리.</summary>
    Out: TArray<Integer>;
    Runs: TArray<TRun>;
  end;

  TOutRow = record
    No: Integer;
    /// <summary>nil 이면 데이터 없는 밴드 자리의 숨긴 행.</summary>
    Tpl: TTplRow;
    Ctx: TInst;
    /// <summary>자리표시자 셀의 완성된 XML(셀 순서). 나머지 셀은 빈 글자.</summary>
    Values: TArray<string>;
  end;

  TChain = TArray<TInst>;

  /// <summary>채운 그림 자리표시자 하나 — 결과 행·열, 서식 행(병합 영역을 찾는다), 그림 내용.</summary>
  TPic = record
    Col: Integer;
    OutRow: Integer;
    TplRow: Integer;
    Data: TBytes;
  end;

  TSheetTpl = class
  public
    Name: string;
    Part: string;
    Raw: TBytes;
    Pfx: string;
    Rows: TObjectList<TTplRow>;
    Root: TBlock;
    Bands: TObjectList<TBand>;
    Blocks: TObjectList<TBlock>;
    LastTpl: Integer;
    HasContent: Boolean;
    HasBands: Boolean;
    // 생성 결과
    Insts: TObjectList<TInst>;
    RootInst: TInst;
    LastOut: Integer;
    OutRows: TList<TOutRow>;
    Pics: TList<TPic>;
    /// <summary>스레드 메모가 달린 서식 셀(행 shl 14 + 열) — 항목마다 복제하지 않는다.</summary>
    Threaded: TDictionary<Int64, Boolean>;
    constructor Create;
    destructor Destroy; override;
    function RootChain: TChain;
    function BandPath(ARow: Integer): TArray<TBand>;
    /// <summary>서식 행 → 결과 행. AChain 이 지나는 밴드는 그 항목을, 아니면 첫(AEnd 면 마지막) 항목을 고른다.</summary>
    function MapRow(ARow: Integer; const AChain: TChain; AEnd: Boolean): Integer;
    /// <summary>수식 안 참조 하나(같은 시트). 절대 참조·채우기 규칙을 더한다.</summary>
    function MapRef(ARow: Integer; ARowAbs, AEnd: Boolean; const AChain: TChain; ATplRow, AOutRow: Integer): Integer;
  end;

function TBlock.Find(ARow: Integer): Integer;
begin
  var L := 0;
  var H := High(Items);
  while L <= H do
  begin
    var M := (L + H) div 2;
    if ARow < Items[M].Tpl then
    begin
      H := M - 1;
    end
    else
    begin
      if ARow >= Items[M].Tpl + Items[M].Span then
      begin
        L := M + 1;
      end
      else
      begin
        Exit(M);
      end;
    end;
  end;

  Result := -1;
end;

constructor TBand.Create;
begin
  inherited Create;
  AllInsts := TList<TInst>.Create;
end;

destructor TBand.Destroy;
begin
  AllInsts.Free;
  inherited;
end;

constructor TSheetTpl.Create;
begin
  inherited Create;
  Rows := TObjectList<TTplRow>.Create(True);
  Bands := TObjectList<TBand>.Create(True);
  Blocks := TObjectList<TBlock>.Create(True);
  Insts := TObjectList<TInst>.Create(True);
  OutRows := TList<TOutRow>.Create;
  Pics := TList<TPic>.Create;
  Threaded := TDictionary<Int64, Boolean>.Create;
end;

destructor TSheetTpl.Destroy;
begin
  Threaded.Free;
  Pics.Free;
  OutRows.Free;
  Insts.Free;
  Blocks.Free;
  Bands.Free;
  Rows.Free;
  inherited;
end;

function TSheetTpl.RootChain: TChain;
begin
  Result := [RootInst];
end;

function TSheetTpl.BandPath(ARow: Integer): TArray<TBand>;
begin
  Result := nil;
  var LBlock := Root;
  while LBlock <> nil do
  begin
    var LIndex := LBlock.Find(ARow);
    if (LIndex < 0) or (LBlock.Items[LIndex].Kind <> ikBand) then
    begin
      Exit;
    end;

    var LBand := LBlock.Items[LIndex].Band;
    if (ARow = LBand.OpenRow) or (ARow = LBand.CloseRow) then
    begin
      Exit;
    end;

    Result := Result + [LBand];
    LBlock := LBand.Body;
  end;
end;

function TSheetTpl.MapRow(ARow: Integer; const AChain: TChain; AEnd: Boolean): Integer;
begin
  if (ARow < 1) or (RootInst = nil) then
  begin
    Exit(ARow);
  end;

  if ARow > LastTpl then
  begin
    Exit(ClampRow(ARow + LastOut - LastTpl));
  end;

  var LInst := RootInst;
  var LBlock := Root;
  var LDepth := 0;
  var LOnChain := True;
  while True do
  begin
    var LIndex := LBlock.Find(ARow);
    if LIndex < 0 then
    begin
      Exit(ARow);
    end;

    var LItem := LBlock.Items[LIndex];
    case LItem.Kind of
      ikRow:
        Exit(LInst.Out[LIndex]);
      ikGap:
        Exit(LInst.Out[LIndex] + ARow - LItem.Tpl);
    end;

    var LRun := LInst.Runs[LInst.Out[LIndex]];
    if ARow = LItem.Band.OpenRow then
    begin
      Exit(LRun.FirstOut);
    end;

    if ARow = LItem.Band.CloseRow then
    begin
      Exit(LRun.LastOut);
    end;

    if Length(LRun.Insts) = 0 then
    begin
      Exit(LRun.FirstOut);
    end;

    if LOnChain and (LDepth + 1 < Length(AChain)) and (AChain[LDepth + 1].Band = LItem.Band) then
    begin
      LInst := AChain[LDepth + 1];
    end
    else
    begin
      LOnChain := False;
      if AEnd then
      begin
        LInst := LRun.Insts[High(LRun.Insts)];
      end
      else
      begin
        LInst := LRun.Insts[0];
      end;
    end;

    LBlock := LItem.Band.Body;
    Inc(LDepth);
  end;
end;

function TSheetTpl.MapRef(ARow: Integer; ARowAbs, AEnd: Boolean; const AChain: TChain;
  ATplRow, AOutRow: Integer): Integer;
begin
  var N := Length(AChain);
  if (N <= 1) or (ATplRow <= 0) or (ARow > LastTpl) then
  begin
    Exit(MapRow(ARow, AChain, AEnd));
  end;

  var LPath := BandPath(ARow);
  if ARowAbs then
  begin
    // 수식이 든 가장 안쪽 밴드 안을 가리키는 절대 행은 엑셀 채우기처럼 첫 항목에 고정한다($C$3 누계의 시작).
    if (Length(LPath) > 0) and (LPath[High(LPath)] = AChain[N - 1].Band) then
    begin
      Exit(MapRow(ARow, Copy(AChain, 0, N - 1), AEnd));
    end;

    Exit(MapRow(ARow, AChain, AEnd));
  end;

  var LTarget := MapRow(ARow, AChain, AEnd);

  // 채우기 규칙: 대상이 수식 쪽 사슬의 한 단계 위 블록에 있고 그 아래 밴드보다 위에 있으면,
  // 그 밴드의 첫 항목에서 잰 만큼 항목을 따라 내려간다(누계 =E2+D3).
  var K := Length(LPath) + 1;
  if K > N - 1 then
  begin
    Exit(LTarget);
  end;

  for var I := 0 to High(LPath) do
  begin
    if AChain[I + 1].Band <> LPath[I] then
    begin
      Exit(LTarget);
    end;
  end;

  if ARow >= AChain[K].Band.OpenRow then
  begin
    Exit(LTarget);
  end;

  var LFirst := MapRow(ATplRow, Copy(AChain, 0, K), False);
  Result := ClampRow(LTarget + AOutRow - LFirst);
end;

function ChainOf(AInst: TInst): TChain;
begin
  Result := nil;
  var LInst := AInst;
  while LInst <> nil do
  begin
    Result := [LInst] + Result;
    LInst := LInst.Parent;
  end;
end;

{$ENDREGION}

{$REGION '자리표시자 글자'}

function ParseSegs(const AText: string): TArray<TSeg>;
begin
  Result := nil;
  if Pos('{{', AText) = 0 then
  begin
    Exit;
  end;

  var LList := TList<TSeg>.Create;
  var SB := TStringBuilder.Create;
  try
    var LHasField := False;
    var I := 1;
    var N := Length(AText);
    while I <= N do
    begin
      if (I < N) and (AText[I] = '{') and (AText[I + 1] = '{') then
      begin
        var LClose := Pos('}}', AText, I + 2);
        if LClose > 0 then
        begin
          var LName := Trim(Copy(AText, I + 2, LClose - I - 2));
          if (LName <> '') and not CharInSet(LName[1], ['#', '^', '/']) then
          begin
            var LSeg: TSeg;
            if SB.Length > 0 then
            begin
              LSeg.IsField := False;
              LSeg.Text := SB.ToString;
              LList.Add(LSeg);
              SB.Clear;
            end;

            LSeg.IsField := True;
            LSeg.Text := LName;
            LList.Add(LSeg);
            LHasField := True;
            I := LClose + 2;
            Continue;
          end;
        end;
      end;

      SB.Append(AText[I]);
      Inc(I);
    end;

    if SB.Length > 0 then
    begin
      var LSeg: TSeg;
      LSeg.IsField := False;
      LSeg.Text := SB.ToString;
      LList.Add(LSeg);
    end;

    if LHasField then
    begin
      Result := LList.ToArray;
    end;
  finally
    SB.Free;
    LList.Free;
  end;
end;

function FieldCount(const ASegs: TArray<TSeg>): Integer;
begin
  Result := 0;
  for var LSeg in ASegs do
  begin
    if LSeg.IsField then
    begin
      Inc(Result);
    end;
  end;
end;

// 셀 글자 전체가 {{#이름}} 이면 1, {{^이름}} 이면 2, {{/이름}} 이면 -1.
function MarkerOf(const AText: string; out AName: string): Integer;
begin
  AName := '';
  var T := Trim(AText);
  if (Length(T) < 5) or not T.StartsWith('{{') or not T.EndsWith('}}') or (Pos('}}', T) <> Length(T) - 1) then
  begin
    Exit(0);
  end;

  var LInner := Trim(Copy(T, 3, Length(T) - 4));
  if LInner = '' then
  begin
    Exit(0);
  end;

  Result := 0;
  case LInner[1] of
    '#':
      Result := 1;
    '^':
      Result := 2;
    '/':
      Result := -1;
  end;

  if Result <> 0 then
  begin
    AName := Trim(Copy(LInner, 2, MaxInt));
    if AName = '' then
    begin
      Result := 0;
    end;
  end;
end;

/// &lt;si&gt;·&lt;is&gt; 안쪽 바이트를 읽는다: 이어 붙인 글자(윗주 제외)와, 서식 있는 글자면 그 조각들.
procedure ParseRichInner(const AInner: TBytes; out APlain: string; out AParts: TArray<TRichPart>);
begin
  APlain := '';
  AParts := nil;
  var LData := Utf8Of('<x>') + AInner + Utf8Of('</x>');
  var LList := TList<TRichPart>.Create;
  var R := TXmlReader.Create(LData);
  try
    LData := R.Data;
    var LIsRich := False;
    var LPos := 3;
    var LPhDepth := 0;
    while R.Next <> xtEof do
    begin
      if R.Token = xtEnd then
      begin
        if (LPhDepth > 0) and (R.Depth = LPhDepth) then
        begin
          LPhDepth := 0;
        end;

        Continue;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.NameIs('r') then
      begin
        LIsRich := True;
        Continue;
      end;

      if (LPhDepth = 0) and R.NameIs('rPh') then
      begin
        LPhDepth := R.Depth;
        Continue;
      end;

      if (LPhDepth = 0) and R.NameIs('t') then
      begin
        var LRaw: TRichPart;
        LRaw.IsText := False;
        LRaw.Raw := TextOf(LData, LPos, R.TokenStart);
        LList.Add(LRaw);

        var LText: TRichPart;
        LText.IsText := True;
        LText.Raw := R.Prefix + 't';
        var LValue := XmlDecodeOoxml(R.ElementText);
        APlain := APlain + LValue;
        LText.Segs := ParseSegs(LValue);
        if LText.Segs = nil then
        begin
          var LSeg: TSeg;
          LSeg.IsField := False;
          LSeg.Text := LValue;
          LText.Segs := [LSeg];
        end;

        LList.Add(LText);
        // 끝 태그는 다음 원문 조각에 넣지 않는다 — 글자 조각을 쓸 때 시작·끝 태그를 함께 쓴다.
        LPos := R.TokenEnd;
      end;
    end;

    var LTail: TRichPart;
    LTail.IsText := False;
    LTail.Raw := TextOf(LData, LPos, Length(LData) - 4);
    LList.Add(LTail);
    if LIsRich then
    begin
      AParts := LList.ToArray;
    end;
  finally
    R.Free;
    LList.Free;
  end;
end;

{$ENDREGION}

{$REGION '작업'}

type
  TReportJob = class
  strict private
    FBook: TXlsxBook;
    FSheets: TObjectList<TSheetTpl>;
    FSstData: TBytes;
    FSstText: TArray<string>;
    FSstStart: TArray<Integer>;
    FSstEnd: TArray<Integer>;
    FStylesPart: string;
    FCalcPart: string;
    FScopes: TList<IXLScope>;
    FNos: TList<Integer>;
    FNext: Integer;
    FCur: TSheetTpl;
    FDerived: TDictionary<Integer, Integer>;
    FXfs: TList<string>;
    FXfBase: Integer;
    FStylesLoaded: Boolean;
    FPartNames: TDictionary<string, Boolean>;
    FMedia: TDictionary<string, string>;
    FTypes: TStringList;
    procedure LoadParts;
    procedure LoadSst(const APart: string);
    procedure ParseSheet(ASheet: TSheetTpl);
    procedure ParseCell(R: TXmlReader; ACells: TList<TTplCell>; var ANextCol: Integer;
      AShared: TDictionary<string, TSharedFormula>; ARowNo: Integer);
    procedure BuildBlocks(ASheet: TSheetTpl);
    function Resolve(const APath: string): TXLValue;
    function ResolveSection(ABand: TBand): IXLList;
    procedure Advance(ACount: Integer);
    procedure AddOutRow(ARow: TTplRow; ACtx: TInst);
    procedure EmitBlock(ABlock: TBlock; AInst: TInst);
    function CellValueXml(const ACell: TTplCell; ATplRow, ARowNo: Integer): string;
    function DerivedDateStyle(AStyle: Integer; AWithTime: Boolean): Integer;
    function SheetByName(const AName: string): TSheetTpl;
    function MapFormula(const AText: string; ASheet: TSheetTpl; const AChain: TChain; ATplRow, AOutRow: Integer): string;
    function MapSqref(ASheet: TSheetTpl; const ASqref: string; AReplicate, ACoalesce: Boolean): string;
    function BuildSheetData(ASheet: TSheetTpl): TBytes;
    function RewriteSheet(ASheet: TSheetTpl): TBytes;
    function RewriteWorkbook(const AData: TBytes): TBytes;
    function RewriteDrawing(ASheet: TSheetTpl; const AData: TBytes): TBytes;
    function RewriteTable(ASheet: TSheetTpl; const AData: TBytes): TBytes;
    procedure CollectThreaded(ASheet: TSheetTpl);
    function RewriteComments(ASheet: TSheetTpl; const AData: TBytes): TBytes;
    function RewriteVml(ASheet: TSheetTpl; const AData: TBytes): TBytes;
    function RewriteChart(const AData: TBytes): TBytes;
    function RewritePivotCache(const AData: TBytes): TBytes;
    function RewriteStyles(const AData: TBytes): TBytes;
    function CurrentPart(AParts: TDictionary<string, TBytes>; const AName: string): TBytes;
    function NewPartName(AParts: TDictionary<string, TBytes>; const APrefix, AExt: string): string;
    function AddRel(AParts: TDictionary<string, TBytes>; const AOwner, AType, ATarget: string): string;
    procedure PlacePictures(ASheet: TSheetTpl; AParts: TDictionary<string, TBytes>);
    procedure AddContentTypes(AParts: TDictionary<string, TBytes>);
    procedure WriteOutput(const AOutputPath: string; AParts: TDictionary<string, TBytes>; ARemoved: TList<string>);
  public
    constructor Create(const ATemplatePath: string);
    destructor Destroy; override;
    procedure Run(const AOutputPath: string; const ARoot: IXLScope);
    procedure Scan(out AFields: TArray<string>; out ABands: TArray<TXLBandFields>);
  end;

function NormPart(const APart: string): string;
begin
  Result := APart.Replace('\', '/').ToLower;
  while Result.StartsWith('/') do
  begin
    Result := Copy(Result, 2, MaxInt);
  end;
end;

constructor TReportJob.Create(const ATemplatePath: string);
begin
  inherited Create;
  FSheets := TObjectList<TSheetTpl>.Create(True);
  FScopes := TList<IXLScope>.Create;
  FNos := TList<Integer>.Create;
  FDerived := TDictionary<Integer, Integer>.Create;
  FXfs := TList<string>.Create;
  FPartNames := TDictionary<string, Boolean>.Create;
  FMedia := TDictionary<string, string>.Create;
  FTypes := TStringList.Create;
  try
    FBook := TXlsxBook.Open(ATemplatePath);
    for var LName in FBook.PartNames do
    begin
      FPartNames.AddOrSetValue(NormPart(LName), True);
    end;

    LoadParts;
  except
    on E: EXLReportException do
    begin
      raise;
    end;
    on E: Exception do
    begin
      raise EXLReportException.Create(xreTemplateOpenFailed, Format(SXLRTemplateOpen, [ATemplatePath, E.Message]));
    end;
  end;

  for var I := 0 to FBook.SheetCount - 1 do
  begin
    var LBookSheet := FBook.Sheet(I);
    if not LBookSheet.IsWorksheet or (LBookSheet.Part = '') then
    begin
      Continue;
    end;

    var LSheet := TSheetTpl.Create;
    FSheets.Add(LSheet);
    LSheet.Name := LBookSheet.Name;
    LSheet.Part := LBookSheet.Part;
    if not FBook.TryReadPart(LSheet.Part, LSheet.Raw) then
    begin
      raise EXLReportException.Create(xreTemplateOpenFailed, Format(SXLRTemplateOpen, [ATemplatePath, LSheet.Part]));
    end;

    try
      ParseSheet(LSheet);
    except
      on E: EXLReportException do
      begin
        raise;
      end;
      on E: Exception do
      begin
        raise EXLReportException.Create(xreTemplateOpenFailed,
          Format(SXLRTemplateOpen, [ATemplatePath, LSheet.Name + ': ' + E.Message]));
      end;
    end;

    BuildBlocks(LSheet);
  end;
end;

destructor TReportJob.Destroy;
begin
  FTypes.Free;
  FMedia.Free;
  FPartNames.Free;
  FXfs.Free;
  FDerived.Free;
  FNos.Free;
  FScopes.Free;
  FSheets.Free;
  FBook.Free;
  inherited;
end;

procedure TReportJob.LoadParts;
begin
  var LRels := FBook.ReadRels(FBook.WorkbookPart);
  try
    for var LPair in LRels.Values do
    begin
      if LPair.Value.EndsWith('/sharedStrings') then
      begin
        LoadSst(LPair.Key);
      end
      else
      begin
        if LPair.Value.EndsWith('/styles') then
        begin
          FStylesPart := LPair.Key;
        end
        else
        begin
          if LPair.Value.EndsWith('/calcChain') then
          begin
            FCalcPart := LPair.Key;
          end;
        end;
      end;
    end;
  finally
    LRels.Free;
  end;
end;

procedure TReportJob.LoadSst(const APart: string);
begin
  var LData: TBytes;
  if not FBook.TryReadPart(APart, LData) then
  begin
    Exit;
  end;

  var LText := TList<string>.Create;
  var LStart := TList<Integer>.Create;
  var LEnd := TList<Integer>.Create;
  var R := TXmlReader.Create(LData);
  try
    FSstData := R.Data;
    while R.Next <> xtEof do
    begin
      if (R.Token <> xtStart) or not R.NameIs('si') then
      begin
        Continue;
      end;

      var LInnerStart := R.TokenEnd;
      var LPlain := '';
      var LDepth := R.Depth;
      var LPhDepth := 0;
      while R.Next <> xtEof do
      begin
        if R.Token = xtEnd then
        begin
          if R.Depth = LDepth then
          begin
            Break;
          end;

          if (LPhDepth > 0) and (R.Depth = LPhDepth) then
          begin
            LPhDepth := 0;
          end;

          Continue;
        end;

        if R.Token <> xtStart then
        begin
          Continue;
        end;

        if (LPhDepth = 0) and R.NameIs('rPh') then
        begin
          LPhDepth := R.Depth;
          Continue;
        end;

        if (LPhDepth = 0) and R.NameIs('t') then
        begin
          LPlain := LPlain + R.ElementText;
        end;
      end;

      LText.Add(XmlDecodeOoxml(LPlain));
      LStart.Add(LInnerStart);
      LEnd.Add(Max(LInnerStart, R.TokenStart));
    end;

    FSstText := LText.ToArray;
    FSstStart := LStart.ToArray;
    FSstEnd := LEnd.ToArray;
  finally
    R.Free;
    LEnd.Free;
    LStart.Free;
    LText.Free;
  end;
end;

procedure TReportJob.ParseCell(R: TXmlReader; ACells: TList<TTplCell>; var ANextCol: Integer;
  AShared: TDictionary<string, TSharedFormula>; ARowNo: Integer);
begin
  var LData := R.Data;
  var LCell := Default(TTplCell);
  var LStart := R.TokenStart;
  var LTag := TextOf(LData, R.TokenStart, R.TokenEnd);
  var LAttrs := R.AttrSource;
  var LType := R.Attr('t');
  LCell.Style := StrToIntDef(R.Attr('s'), 0);
  var LRef: string;
  var LRow, LCol: Integer;
  if R.TryAttr('r', LRef) and XlsxParseRef(LRef, LRow, LCol) then
  begin
    LCell.Col := LCol;
  end
  else
  begin
    LCell.Col := ANextCol;
  end;

  ANextCol := LCell.Col + 1;

  var LValue := '';
  var LHasF := False;
  var LFAttrs := '';
  var LFText := '';
  var LHasInline := False;
  var LInlineStart := 0;
  var LInlineEnd := 0;
  if not R.SelfClosing then
  begin
    var LDepth := R.Depth;
    while R.Next <> xtEof do
    begin
      if (R.Token = xtEnd) and (R.Depth = LDepth) then
      begin
        Break;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.NameIs('v') then
      begin
        LValue := R.ElementText;
      end
      else
      begin
        if R.NameIs('f') then
        begin
          LHasF := True;
          LFAttrs := R.AttrSource;
          LFText := R.ElementText;
        end
        else
        begin
          if R.NameIs('is') then
          begin
            LHasInline := True;
            LInlineStart := R.TokenEnd;
            R.Skip;
            LInlineEnd := Max(LInlineStart, R.TokenStart);
          end
          else
          begin
            R.Skip;
          end;
        end;
      end;
    end;
  end
  else
  begin
    R.Next;
  end;

  var LEnd := R.TokenEnd;
  LCell.Attrs := RemoveAttr(RemoveAttr(LAttrs, 'r'), 't');

  var LFType := AttrValue(LFAttrs, 't');
  if LHasF and (LFType <> 'dataTable') then
  begin
    LCell.Kind := ckFormula;
    LCell.Formula := LFText;
    LCell.FAttrs := LFAttrs;
    if LFType = 'shared' then
    begin
      var LSi := AttrValue(LFAttrs, 'si');
      var LMaster: TSharedFormula;
      if (LFText <> '') or not AShared.TryGetValue(LSi, LMaster) then
      begin
        LMaster.Formula := LFText;
        LMaster.Row := ARowNo;
        LMaster.Col := LCell.Col;
        AShared.AddOrSetValue(LSi, LMaster);
      end
      else
      begin
        LCell.Formula := ShiftFormula(LMaster.Formula, ARowNo - LMaster.Row, LCell.Col - LMaster.Col);
      end;

      LCell.FAttrs := RemoveAttr(RemoveAttr(RemoveAttr(LFAttrs, 't'), 'ref'), 'si');
    end
    else
    begin
      if LFType = 'array' then
      begin
        LCell.IsArray := True;
        LCell.ArrayRef := AttrValue(LFAttrs, 'ref');
        LCell.FAttrs := RemoveAttr(LFAttrs, 'ref');
      end;
    end;

    ACells.Add(LCell);
    Exit;
  end;

  var LText := '';
  var LRich: TArray<TRichPart> := nil;
  var LIsText := False;
  if (LType = 's') and (LValue <> '') then
  begin
    var LIndex := StrToIntDef(Trim(LValue), -1);
    if (LIndex >= 0) and (LIndex < Length(FSstText)) then
    begin
      LText := FSstText[LIndex];
      LIsText := True;
      if Pos('{{', LText) > 0 then
      begin
        var LPlain: string;
        ParseRichInner(Copy(FSstData, FSstStart[LIndex], FSstEnd[LIndex] - FSstStart[LIndex]), LPlain, LRich);
      end;
    end;
  end
  else
  begin
    if LHasInline then
    begin
      LIsText := True;
      ParseRichInner(Copy(LData, LInlineStart, LInlineEnd - LInlineStart), LText, LRich);
    end;
  end;

  if LIsText then
  begin
    LCell.Segs := ParseSegs(LText);
  end;

  if LCell.Segs <> nil then
  begin
    LCell.Kind := ckText;
    LCell.Whole := (FieldCount(LCell.Segs) = 1) and (Length(ParseSegs(Trim(LText))) = 1);
    if LRich <> nil then
    begin
      var LCount := 0;
      for var LPart in LRich do
      begin
        if LPart.IsText then
        begin
          Inc(LCount, FieldCount(LPart.Segs));
        end;
      end;

      // 자리표시자가 서식 조각 사이에 걸쳐 있으면 서식을 버리고 글자로 채운다.
      if LCount = FieldCount(LCell.Segs) then
      begin
        LCell.Rich := LRich;
      end;
    end;

    ACells.Add(LCell);
    Exit;
  end;

  // 그대로 옮길 셀: r 값 앞뒤 바이트를 떼어 둔다.
  LCell.Kind := ckRaw;
  var LRawText := TextOf(LData, LStart, LEnd);
  var LFrom, LValStart, LValEnd: Integer;
  if FindAttr(LTag, 'r', LFrom, LValStart, LValEnd) then
  begin
    LCell.HasRef := True;
    LCell.Head := Utf8Of(Copy(LRawText, 1, LValStart - 1));
    LCell.Tail := Utf8Of(Copy(LRawText, LValEnd, MaxInt));
  end
  else
  begin
    LCell.Head := Copy(LData, LStart, LEnd - LStart);
  end;

  if LIsText then
  begin
    LCell.Marker := MarkerOf(LText, LCell.MarkerName);
  end;

  ACells.Add(LCell);
end;

procedure TReportJob.ParseSheet(ASheet: TSheetTpl);
begin
  var LShared := TDictionary<string, TSharedFormula>.Create;
  var LCells := TList<TTplCell>.Create;
  var R := TXmlReader.Create(ASheet.Raw);
  try
    ASheet.Raw := R.Data;
    while R.Next <> xtEof do
    begin
      if (R.Token <> xtStart) or (R.Depth <> 2) or not R.NameIs('sheetData') then
      begin
        Continue;
      end;

      ASheet.Pfx := R.Prefix;
      var LDataDepth := R.Depth;
      var LNextRow := 1;
      while R.Next <> xtEof do
      begin
        if (R.Token = xtEnd) and (R.Depth = LDataDepth) then
        begin
          Break;
        end;

        if R.Token <> xtStart then
        begin
          Continue;
        end;

        if not R.NameIs('row') then
        begin
          R.Skip;
          Continue;
        end;

        var LRow := TTplRow.Create;
        ASheet.Rows.Add(LRow);
        LRow.Attrs := RemoveAttr(R.AttrSource, 'r');
        LRow.Row := StrToIntDef(R.Attr('r'), 0);
        if (LRow.Row < LNextRow) or (LRow.Row > MAX_ROW) then
        begin
          LRow.Row := LNextRow;
        end;

        LNextRow := LRow.Row + 1;
        LCells.Clear;
        if R.SelfClosing then
        begin
          R.Next;
        end
        else
        begin
          var LRowDepth := R.Depth;
          var LNextCol := 1;
          while R.Next <> xtEof do
          begin
            if (R.Token = xtEnd) and (R.Depth = LRowDepth) then
            begin
              Break;
            end;

            if R.Token <> xtStart then
            begin
              Continue;
            end;

            if R.NameIs('c') then
            begin
              ParseCell(R, LCells, LNextCol, LShared, LRow.Row);
            end
            else
            begin
              R.Skip;
            end;
          end;
        end;

        // 표시 셀이 하나라도 있으면 행 전체가 표시 행이다(다른 셀은 결과에 남지 않는다).
        for var I := 0 to LCells.Count - 1 do
        begin
          if (LCells[I].Marker <> 0) and (LRow.Marker = 0) then
          begin
            LRow.Marker := LCells[I].Marker;
            LRow.MarkerName := LCells[I].MarkerName;
          end;
        end;

        if LRow.Marker <> 0 then
        begin
          LRow.Cells := nil;
          ASheet.HasContent := True;
          ASheet.HasBands := True;
        end
        else
        begin
          LRow.Cells := LCells.ToArray;
          for var LCell in LRow.Cells do
          begin
            if LCell.Kind = ckText then
            begin
              LRow.HasText := True;
            end;

            if LCell.Kind = ckFormula then
            begin
              LRow.HasFormula := True;
            end;
          end;

          ASheet.HasContent := ASheet.HasContent or LRow.HasText;
        end;
      end;

      Break;
    end;
  finally
    R.Free;
    LCells.Free;
    LShared.Free;
  end;
end;

procedure TReportJob.BuildBlocks(ASheet: TSheetTpl);
type
  TFrame = record
    Band: TBand;
    Items: TList<TItem>;
  end;
begin
  var LStack := TList<TFrame>.Create;
  try
    var LRootFrame: TFrame;
    LRootFrame.Band := nil;
    LRootFrame.Items := TList<TItem>.Create;
    LStack.Add(LRootFrame);
    try
      var LCursor := 1;
      for var LRow in ASheet.Rows do
      begin
        var LTop := LStack.Last;
        if LRow.Row > LCursor then
        begin
          var LGap := Default(TItem);
          LGap.Kind := ikGap;
          LGap.Tpl := LCursor;
          LGap.Span := LRow.Row - LCursor;
          LTop.Items.Add(LGap);
        end;

        LCursor := LRow.Row + 1;
        if LRow.Marker > 0 then
        begin
          var LBand := TBand.Create;
          ASheet.Bands.Add(LBand);
          LBand.Name := LRow.MarkerName;
          LBand.Inverted := LRow.Marker = 2;
          LBand.OpenRow := LRow.Row;
          LBand.Parent := LTop.Band;
          var LFrame: TFrame;
          LFrame.Band := LBand;
          LFrame.Items := TList<TItem>.Create;
          LStack.Add(LFrame);
          Continue;
        end;

        if LRow.Marker = -1 then
        begin
          if (LTop.Band = nil) or not SameText(LTop.Band.Name, LRow.MarkerName) then
          begin
            raise EXLReportException.Create(xreTemplateSyntax,
              Format(SXLRBandMismatch, [LRow.MarkerName, ASheet.Name, LRow.Row]));
          end;

          var LBand := LTop.Band;
          LBand.CloseRow := LRow.Row;
          LBand.Body := TBlock.Create;
          ASheet.Blocks.Add(LBand.Body);
          LBand.Body.Items := LTop.Items.ToArray;
          LTop.Items.Free;
          LStack.Delete(LStack.Count - 1);

          var LItem := Default(TItem);
          LItem.Kind := ikBand;
          LItem.Tpl := LBand.OpenRow;
          LItem.Span := LBand.CloseRow - LBand.OpenRow + 1;
          LItem.Band := LBand;
          LStack.Last.Items.Add(LItem);
          Continue;
        end;

        var LItem := Default(TItem);
        LItem.Kind := ikRow;
        LItem.Tpl := LRow.Row;
        LItem.Span := 1;
        LItem.Row := LRow;
        LTop.Items.Add(LItem);
      end;

      if LStack.Count > 1 then
      begin
        var LBand := LStack.Last.Band;
        raise EXLReportException.Create(xreTemplateSyntax,
          Format(SXLRBandUnclosed, [LBand.Name, ASheet.Name, LBand.OpenRow]));
      end;

      ASheet.Root := TBlock.Create;
      ASheet.Blocks.Add(ASheet.Root);
      ASheet.Root.Items := LStack[0].Items.ToArray;
      ASheet.LastTpl := LCursor - 1;
    finally
      for var I := 0 to LStack.Count - 1 do
      begin
        LStack[I].Items.Free;
      end;
    end;
  finally
    LStack.Free;
  end;
end;

function TReportJob.Resolve(const APath: string): TXLValue;
begin
  if (APath = '_no') and (FNos.Count > 0) then
  begin
    Exit(TXLValue.FromInt(FNos.Last));
  end;

  for var I := FScopes.Count - 1 downto 0 do
  begin
    if FScopes[I].TryGetValue(APath, Result) then
    begin
      Exit;
    end;
  end;

  Result := TXLValue.Null;
end;

function IsTruthy(const AValue: TXLValue): Boolean;
begin
  case AValue.Kind of
    xvBool, xvInt:
      Result := AValue.Int <> 0;
    xvFloat:
      Result := (AValue.Num <> 0) and not IsNan(AValue.Num);
    xvStr, xvDecimal:
      Result := AValue.Str <> '';
    xvDate:
      Result := True;
    xvBytes:
      Result := Length(AValue.Bytes) > 0;
  else
    Result := False;
  end;
end;

// 밴드가 펼칠 목록. 목록·객체면 그것을, 홑값이면 참일 때 항목 하나를(빈 목록이면 nil).
// 안쪽 자리부터 찾아 이름이 처음 나온 자리에서 멈춘다 — 안쪽 홑값이 바깥 목록에 가리지 않게.
function TReportJob.ResolveSection(ABand: TBand): IXLList;
begin
  Result := nil;
  for var I := FScopes.Count - 1 downto 0 do
  begin
    if FScopes[I].TryGetList(ABand.Name, Result) then
    begin
      Break;
    end;

    var LValue: TXLValue;
    if FScopes[I].TryGetValue(ABand.Name, LValue) then
    begin
      if IsTruthy(LValue) then
      begin
        Result := TOnceList.Create(TItemScope.Create(LValue));
      end;

      Break;
    end;
  end;

  if not ABand.Inverted then
  begin
    Exit;
  end;

  var LAny := False;
  if Result <> nil then
  begin
    try
      LAny := Result.MoveNext;
    finally
      Result.Finish;
    end;
  end;

  Result := nil;
  if not LAny then
  begin
    Result := TOnceList.Create(TItemScope.Create(TXLValue.Null));
  end;
end;

procedure TReportJob.Advance(ACount: Integer);
begin
  if Int64(FNext) + ACount - 1 > MAX_ROW then
  begin
    raise EXLReportException.Create(xreInternal, Format(SXLRTooManyRows, [FCur.Name]));
  end;

  Inc(FNext, ACount);
end;

function ValueText(const AValue: TXLValue): string;
begin
  case AValue.Kind of
    xvBool:
      if AValue.Int <> 0 then
      begin
        Result := 'TRUE';
      end
      else
      begin
        Result := 'FALSE';
      end;
    xvInt:
      Result := IntToStr(AValue.Int);
    xvFloat:
      Result := XlsxFormatG15(AValue.Num);
    xvStr, xvDecimal:
      Result := AValue.Str;
    xvDate:
      if Frac(AValue.Num) = 0 then
      begin
        Result := FormatDateTime('yyyy"-"mm"-"dd', AValue.Num, TFormatSettings.Invariant);
      end
      else
      begin
        if Trunc(AValue.Num) = 0 then
        begin
          Result := FormatDateTime('hh":"nn":"ss', AValue.Num, TFormatSettings.Invariant);
        end
        else
        begin
          Result := FormatDateTime('yyyy"-"mm"-"dd" "hh":"nn":"ss', AValue.Num, TFormatSettings.Invariant);
        end;
      end;
  else
    Result := '';
  end;
end;

// yyyy-mm-dd · yyyy-mm-ddThh:nn[:ss[.zzz]] · yyyy-mm-dd hh:nn:ss · hh:nn[:ss]. 끝의 Z·시간대는 무시한다.
function TryParseIsoDate(const AText: string; out AValue: TDateTime): Boolean;

  function Num(const S: string; AFrom, ALen: Integer; out AOut: Integer): Boolean;
  begin
    AOut := 0;
    if AFrom + ALen - 1 > Length(S) then
    begin
      Exit(False);
    end;

    for var I := AFrom to AFrom + ALen - 1 do
    begin
      if not CharInSet(S[I], ['0'..'9']) then
      begin
        Exit(False);
      end;

      AOut := AOut * 10 + Ord(S[I]) - Ord('0');
    end;

    Result := True;
  end;

  function ParseTime(const S: string; AFrom: Integer; out ATime: TDateTime): Boolean;
  begin
    var H, N, LSec, LMs: Integer;
    if not Num(S, AFrom, 2, H) or (AFrom + 2 > Length(S)) or (S[AFrom + 2] <> ':') or not Num(S, AFrom + 3, 2, N) then
    begin
      Exit(False);
    end;

    LSec := 0;
    LMs := 0;
    var P := AFrom + 5;
    if (P <= Length(S)) and (S[P] = ':') then
    begin
      if not Num(S, P + 1, 2, LSec) then
      begin
        Exit(False);
      end;

      P := P + 3;
      if (P <= Length(S)) and (S[P] = '.') then
      begin
        Inc(P);
        var LDigits := 0;
        while (P <= Length(S)) and CharInSet(S[P], ['0'..'9']) do
        begin
          if LDigits < 3 then
          begin
            LMs := LMs * 10 + Ord(S[P]) - Ord('0');
            Inc(LDigits);
          end;

          Inc(P);
        end;

        while LDigits < 3 do
        begin
          LMs := LMs * 10;
          Inc(LDigits);
        end;
      end;
    end;

    if (P <= Length(S)) and not CharInSet(S[P], ['Z', '+', '-']) then
    begin
      Exit(False);
    end;

    Result := TryEncodeTime(H, N, LSec, LMs, ATime);
  end;

begin
  AValue := 0;
  var S := Trim(AText);
  var Y, M, D: Integer;
  if (Length(S) >= 10) and Num(S, 1, 4, Y) and (S[5] = '-') and Num(S, 6, 2, M) and (S[8] = '-') and Num(S, 9, 2, D) then
  begin
    var LDate: TDateTime;
    if not TryEncodeDate(Y, M, D, LDate) then
    begin
      Exit(False);
    end;

    if Length(S) = 10 then
    begin
      AValue := LDate;
      Exit(True);
    end;

    if not CharInSet(S[11], ['T', 't', ' ']) then
    begin
      Exit(False);
    end;

    var LTime: TDateTime;
    if not ParseTime(S, 12, LTime) then
    begin
      Exit(False);
    end;

    AValue := LDate + LTime;
    Exit(True);
  end;

  var LTime: TDateTime;
  Result := (Length(S) >= 5) and ParseTime(S, 1, LTime);
  if Result then
  begin
    AValue := LTime;
  end;
end;

// 그림 파일의 종류(확장자)와 픽셀 크기. PNG·JPEG·GIF·BMP 만 안다.
function ImageInfo(const AData: TBytes; out AExt: string; out AWidth, AHeight: Integer): Boolean;

  function BE16(I: Integer): Integer;
  begin
    Result := (AData[I] shl 8) or AData[I + 1];
  end;

  function LE32(I: Integer): Integer;
  begin
    Result := Integer(Cardinal(AData[I]) or (Cardinal(AData[I + 1]) shl 8) or (Cardinal(AData[I + 2]) shl 16) or
      (Cardinal(AData[I + 3]) shl 24));
  end;

begin
  AExt := '';
  AWidth := 0;
  AHeight := 0;
  var N := Length(AData);
  var LKind := ImageFileKindOf(AData);
  if (N >= 24) and (LKind = ikPng) then
  begin
    AExt := 'png';
    AWidth := (BE16(16) shl 16) or BE16(18);
    AHeight := (BE16(20) shl 16) or BE16(22);
  end
  else
  begin
    if (N >= 10) and (LKind = ikGif) then
    begin
      AExt := 'gif';
      AWidth := AData[6] or (AData[7] shl 8);
      AHeight := AData[8] or (AData[9] shl 8);
    end
    else
    begin
      if (N >= 26) and (LKind = ikBmp) then
      begin
        AExt := 'bmp';
        AWidth := LE32(18);
        AHeight := Abs(LE32(22));
      end
      else
      begin
        if LKind = ikJpeg then
        begin
          // SOFn 마커(C4·C8·CC 제외)에 높이·너비가 있다.
          var I := 2;
          while I + 9 < N do
          begin
            if AData[I] <> $FF then
            begin
              Break;
            end;

            var LMarker := AData[I + 1];
            if LMarker = $FF then
            begin
              Inc(I);
              Continue;
            end;

            if (LMarker >= $C0) and (LMarker <= $CF) and not (LMarker in [$C4, $C8, $CC]) then
            begin
              AExt := 'jpeg';
              AHeight := BE16(I + 5);
              AWidth := BE16(I + 7);
              Break;
            end;

            Inc(I, 2 + BE16(I + 2));
          end;
        end;
      end;
    end;
  end;

  Result := (AExt <> '') and (AWidth > 0) and (AHeight > 0);
end;

// 그림 자리표시자의 값 → 그림 내용. 이진 값, data: URI(base64), 있는 파일의 경로를 받는다. 아니면 빈 배열.
function ImageBytes(const AValue: TXLValue): TBytes;
begin
  Result := nil;
  if AValue.Kind = xvBytes then
  begin
    Exit(AValue.Bytes);
  end;

  if AValue.Kind <> xvStr then
  begin
    Exit;
  end;

  var S := Trim(AValue.Str);
  if S = '' then
  begin
    Exit;
  end;

  try
    if S.StartsWith('data:', True) then
    begin
      var LComma := Pos(',', S);
      if (LComma > 0) and (Pos(';base64', Copy(S, 1, LComma).ToLower) > 0) then
      begin
        Result := TNetEncoding.Base64.DecodeStringToBytes(Copy(S, LComma + 1, MaxInt));
      end;

      Exit;
    end;

    if TFile.Exists(S) then
    begin
      Result := TFile.ReadAllBytes(S);
    end;
  except
    // 주의: 읽지 못한 그림은 빈 셀로 둔다 — 그림 하나 때문에 리포트 전체가 실패하지 않게.
    Result := nil;
  end;
end;

function TReportJob.CellValueXml(const ACell: TTplCell; ATplRow, ARowNo: Integer): string;
begin
  var P := FCur.Pfx;
  var LRef := ColLetters(ACell.Col) + IntToStr(ARowNo);
  var LAttrs := ACell.Attrs;

  if ACell.Whole then
  begin
    var LName := '';
    for var LSeg in ACell.Segs do
    begin
      if LSeg.IsField then
      begin
        LName := LSeg.Text;
      end;
    end;

    // {{img:이름}} — 셀은 비우고(서식은 남긴다) 그림을 그 위에 얹는다.
    if LName.StartsWith('img:', True) then
    begin
      var LPic := Default(TPic);
      LPic.Data := ImageBytes(Resolve(Trim(Copy(LName, 5, MaxInt))));
      var LExt: string;
      var LW, LH: Integer;
      if ImageInfo(LPic.Data, LExt, LW, LH) then
      begin
        LPic.Col := ACell.Col;
        LPic.OutRow := ARowNo;
        LPic.TplRow := ATplRow;
        FCur.Pics.Add(LPic);
      end;

      Exit('<' + P + 'c r="' + LRef + '"' + LAttrs + '/>');
    end;

    var LValue := Resolve(LName);

    if LValue.Kind = xvStr then
    begin
      var LDate: TDateTime;
      if FBook.IsDateStyle(ACell.Style) and TryParseIsoDate(LValue.Str, LDate) then
      begin
        LValue := TXLValue.FromDate(LDate);
      end;
    end;

    // 15자리를 넘는 정수(긴 번호)를 숫자 셀에 쓰면 엑셀이 끝자리를 0 으로 바꾼다 — 아래의 글자 셀로 내려간다.
    if LValue.Kind = xvInt then
    begin
      var LWhole: TDecimal := LValue.Int;
      if LWhole.SignificantDigits > MAX_CELL_DIGITS then
      begin
        LValue := TXLValue.FromDecimal(LWhole);
      end;
    end;

    if (LValue.Kind = xvFloat) and (IsNan(LValue.Num) or IsInfinite(LValue.Num)) then
    begin
      LValue := TXLValue.Null;
    end;

    case LValue.Kind of
      xvNull:
        Exit('<' + P + 'c r="' + LRef + '"' + LAttrs + '/>');
      xvInt:
        Exit('<' + P + 'c r="' + LRef + '"' + LAttrs + '><' + P + 'v>' + IntToStr(LValue.Int) + '</' + P + 'v></' +
          P + 'c>');
      xvFloat:
        Exit('<' + P + 'c r="' + LRef + '"' + LAttrs + '><' + P + 'v>' + XlsxFormatRoundTrip(LValue.Num) + '</' + P +
          'v></' + P + 'c>');
      xvBool:
        Exit('<' + P + 'c r="' + LRef + '" t="b"' + LAttrs + '><' + P + 'v>' + IntToStr(LValue.Int) + '</' + P +
          'v></' + P + 'c>');
      xvDate:
        begin
          var LSerial: Double := LValue.Num;
          if FBook.Date1904 then
          begin
            LSerial := LSerial - 1462;
          end
          else
          begin
            // 엑셀은 1900-02-29(직렬 60)가 있다고 센다 — 1900-03-01 앞 날짜는 하루 당긴다.
            if (LSerial >= 1) and (LSerial < 61) then
            begin
              LSerial := LSerial - 1;
            end;
          end;

          if not FBook.IsDateStyle(ACell.Style) then
          begin
            LAttrs := SetAttr(LAttrs, 's', IntToStr(DerivedDateStyle(ACell.Style, Frac(LValue.Num) <> 0)));
          end;

          Exit('<' + P + 'c r="' + LRef + '"' + LAttrs + '><' + P + 'v>' + XlsxFormatRoundTrip(LSerial) + '</' + P +
            'v></' + P + 'c>');
        end;
    end;
  end;

  var LInner: string;
  if ACell.Rich <> nil then
  begin
    LInner := '';
    for var LPart in ACell.Rich do
    begin
      if not LPart.IsText then
      begin
        LInner := LInner + LPart.Raw;
        Continue;
      end;

      var LText := '';
      for var LSeg in LPart.Segs do
      begin
        if LSeg.IsField then
        begin
          LText := LText + ValueText(Resolve(LSeg.Text));
        end
        else
        begin
          LText := LText + LSeg.Text;
        end;
      end;

      LInner := LInner + '<' + LPart.Raw + ' xml:space="preserve">' + XmlEscape(LText) + '</' + LPart.Raw + '>';
    end;
  end
  else
  begin
    var LText := '';
    for var LSeg in ACell.Segs do
    begin
      if LSeg.IsField then
      begin
        LText := LText + ValueText(Resolve(LSeg.Text));
      end
      else
      begin
        LText := LText + LSeg.Text;
      end;
    end;

    LInner := '<' + P + 't xml:space="preserve">' + XmlEscape(LText) + '</' + P + 't>';
  end;

  Result := '<' + P + 'c r="' + LRef + '" t="inlineStr"' + LAttrs + '><' + P + 'is>' + LInner + '</' + P + 'is></' +
    P + 'c>';
end;

procedure TReportJob.AddOutRow(ARow: TTplRow; ACtx: TInst);
begin
  var LOut := Default(TOutRow);
  LOut.No := FNext;
  LOut.Tpl := ARow;
  LOut.Ctx := ACtx;
  Advance(1);
  if (ARow <> nil) and ARow.HasText then
  begin
    SetLength(LOut.Values, Length(ARow.Cells));
    for var I := 0 to High(ARow.Cells) do
    begin
      if ARow.Cells[I].Kind = ckText then
      begin
        LOut.Values[I] := CellValueXml(ARow.Cells[I], ARow.Row, LOut.No);
      end;
    end;
  end;

  FCur.OutRows.Add(LOut);
end;

procedure TReportJob.EmitBlock(ABlock: TBlock; AInst: TInst);
begin
  SetLength(AInst.Out, Length(ABlock.Items));
  for var I := 0 to High(ABlock.Items) do
  begin
    var LItem := ABlock.Items[I];
    case LItem.Kind of
      ikRow:
        begin
          AInst.Out[I] := FNext;
          AddOutRow(LItem.Row, AInst);
        end;
      ikGap:
        begin
          AInst.Out[I] := FNext;
          Advance(LItem.Span);
        end;
      ikBand:
        begin
          var LRunIndex := Length(AInst.Runs);
          SetLength(AInst.Runs, LRunIndex + 1);
          AInst.Out[I] := LRunIndex;
          var LFirst := FNext;
          var LInsts := TList<TInst>.Create;
          try
            var LList := ResolveSection(LItem.Band);
            if LList <> nil then
            begin
              try
                var LNo := 0;
                while LList.MoveNext do
                begin
                  Inc(LNo);
                  var LInst := TInst.Create;
                  FCur.Insts.Add(LInst);
                  LInst.Band := LItem.Band;
                  LInst.Parent := AInst;
                  LInsts.Add(LInst);
                  LItem.Band.AllInsts.Add(LInst);
                  FScopes.Add(LList.Current);
                  FNos.Add(LNo);
                  try
                    EmitBlock(LItem.Band.Body, LInst);
                  finally
                    FNos.Delete(FNos.Count - 1);
                    FScopes.Delete(FScopes.Count - 1);
                  end;
                end;
              finally
                LList.Finish;
              end;
            end;

            if FNext = LFirst then
            begin
              AddOutRow(nil, AInst);
            end;

            AInst.Runs[LRunIndex].Insts := LInsts.ToArray;
            AInst.Runs[LRunIndex].FirstOut := LFirst;
            AInst.Runs[LRunIndex].LastOut := FNext - 1;
          finally
            LInsts.Free;
          end;
        end;
    end;
  end;
end;

function TReportJob.DerivedDateStyle(AStyle: Integer; AWithTime: Boolean): Integer;
begin
  var LKey := AStyle * 2 + Ord(AWithTime);
  if FDerived.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  if not FStylesLoaded then
  begin
    FStylesLoaded := True;
    var LData: TBytes;
    if (FStylesPart <> '') and FBook.TryReadPart(FStylesPart, LData) then
    begin
      var R := TXmlReader.Create(LData);
      try
        LData := R.Data;
        while R.Next <> xtEof do
        begin
          if (R.Token = xtStart) and R.NameIs('cellXfs') then
          begin
            var LDepth := R.Depth;
            while R.Next <> xtEof do
            begin
              if (R.Token = xtEnd) and (R.Depth = LDepth) then
              begin
                Break;
              end;

              if (R.Token = xtStart) and R.NameIs('xf') then
              begin
                var LStart := R.TokenStart;
                R.Skip;
                FXfs.Add(TextOf(LData, LStart, R.TokenEnd));
              end;
            end;

            Break;
          end;
        end;
      finally
        R.Free;
      end;
    end;

    FXfBase := FXfs.Count;
  end;

  var LBase := '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>';
  if (AStyle >= 0) and (AStyle < FXfBase) then
  begin
    LBase := FXfs[AStyle];
  end;

  // 서식 없는 xf 꼴(<xf .../>)과 자식이 있는 꼴(<xf ...>...</xf>) 모두 시작 태그만 고친다.
  var LClose := Pos('>', LBase);
  var LTag := Copy(LBase, 1, LClose);
  var LRest := Copy(LBase, LClose + 1, MaxInt);
  var LFmt := '14';
  if AWithTime then
  begin
    LFmt := '22';
  end;

  LTag := SetAttr(SetAttr(LTag, 'numFmtId', LFmt), 'applyNumberFormat', '1');
  Result := FXfs.Count;
  FXfs.Add(LTag + LRest);
  FDerived.Add(LKey, Result);
end;

function TReportJob.SheetByName(const AName: string): TSheetTpl;
begin
  for var LSheet in FSheets do
  begin
    if SameText(LSheet.Name, AName) then
    begin
      Exit(LSheet);
    end;
  end;

  Result := nil;
end;

function TReportJob.MapFormula(const AText: string; ASheet: TSheetTpl; const AChain: TChain;
  ATplRow, AOutRow: Integer): string;
begin
  Result := TransformFormula(AText,
    procedure(const ASheetName: string; AHasSheet: Boolean; var ARow: Integer; ARowAbs: Boolean; var ACol: Integer;
      AColAbs: Boolean; AIsEnd: Boolean)
    begin
      if ARow = 0 then
      begin
        Exit;
      end;

      var LSheet := ASheet;
      if AHasSheet then
      begin
        LSheet := SheetByName(ASheetName);
      end;

      if (LSheet = nil) or (LSheet.RootInst = nil) then
      begin
        Exit;
      end;

      if LSheet <> ASheet then
      begin
        ARow := LSheet.MapRow(ARow, LSheet.RootChain, AIsEnd);
        Exit;
      end;

      ARow := LSheet.MapRef(ARow, ARowAbs, AIsEnd, AChain, ATplRow, AOutRow);
    end);
end;

type
  TArea = record
    R1, C1, R2, C2: Integer;
    Single: Boolean;
  end;

function ParseArea(const AText: string; out AArea: TArea): Boolean;
begin
  AArea := Default(TArea);
  var S := AText.Replace('$', '');
  var LColon := Pos(':', S);
  if LColon = 0 then
  begin
    Result := XlsxParseRef(S, AArea.R1, AArea.C1);
    AArea.R2 := AArea.R1;
    AArea.C2 := AArea.C1;
    AArea.Single := True;
    Exit;
  end;

  Result := XlsxParseRef(Copy(S, 1, LColon - 1), AArea.R1, AArea.C1) and
    XlsxParseRef(Copy(S, LColon + 1, MaxInt), AArea.R2, AArea.C2);
end;

function FormatArea(const AArea: TArea): string;
begin
  Result := ColLetters(AArea.C1) + IntToStr(AArea.R1);
  if not AArea.Single or (AArea.R1 <> AArea.R2) or (AArea.C1 <> AArea.C2) then
  begin
    Result := Result + ':' + ColLetters(AArea.C2) + IntToStr(AArea.R2);
  end;
end;

// 영역 하나를 옮긴다. AReplicate 면 영역이 한 밴드 안에 들어 있을 때 그 밴드의 항목마다 하나씩 낸다.
procedure MapAreaTo(ASheet: TSheetTpl; const AArea: TArea; AReplicate: Boolean; AOut: TList<TArea>);
begin
  if AReplicate then
  begin
    var LPath1 := ASheet.BandPath(AArea.R1);
    var LPath2 := ASheet.BandPath(AArea.R2);
    var LBand: TBand := nil;
    for var I := 0 to Min(High(LPath1), High(LPath2)) do
    begin
      if LPath1[I] <> LPath2[I] then
      begin
        Break;
      end;

      LBand := LPath1[I];
    end;

    if (LBand <> nil) and (LBand.AllInsts.Count > 0) then
    begin
      for var LInst in LBand.AllInsts do
      begin
        var LChain := ChainOf(LInst);
        var LArea := AArea;
        LArea.R1 := ASheet.MapRow(AArea.R1, LChain, False);
        LArea.R2 := ASheet.MapRow(AArea.R2, LChain, True);
        AOut.Add(LArea);
      end;

      Exit;
    end;
  end;

  var LArea := AArea;
  if AArea.Single then
  begin
    LArea.R1 := ASheet.MapRow(AArea.R1, ASheet.RootChain, False);
    LArea.R2 := LArea.R1;
  end
  else
  begin
    LArea.R1 := ASheet.MapRow(AArea.R1, ASheet.RootChain, False);
    LArea.R2 := ASheet.MapRow(AArea.R2, ASheet.RootChain, True);
  end;

  AOut.Add(LArea);
end;

function TReportJob.MapSqref(ASheet: TSheetTpl; const ASqref: string; AReplicate, ACoalesce: Boolean): string;
begin
  var LAreas := TList<TArea>.Create;
  try
    var LKeep := '';
    for var LPart in ASqref.Split([' '], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LArea: TArea;
      if ParseArea(LPart, LArea) then
      begin
        MapAreaTo(ASheet, LArea, AReplicate, LAreas);
      end
      else
      begin
        LKeep := LKeep + ' ' + LPart;
      end;
    end;

    var SB := TStringBuilder.Create;
    try
      var I := 0;
      while I < LAreas.Count do
      begin
        var LArea := LAreas[I];
        if ACoalesce then
        begin
          while (I + 1 < LAreas.Count) and (LAreas[I + 1].C1 = LArea.C1) and (LAreas[I + 1].C2 = LArea.C2) and
            (LAreas[I + 1].R1 = LArea.R2 + 1) do
          begin
            Inc(I);
            LArea.R2 := LAreas[I].R2;
            LArea.Single := False;
          end;
        end;

        if SB.Length > 0 then
        begin
          SB.Append(' ');
        end;

        SB.Append(FormatArea(LArea));
        Inc(I);
      end;

      Result := Trim(SB.ToString + LKeep);
    finally
      SB.Free;
    end;
  finally
    LAreas.Free;
  end;
end;

function TReportJob.BuildSheetData(ASheet: TSheetTpl): TBytes;
begin
  var P := ASheet.Pfx;
  var LOut := TBytesStream.Create;
  try
    var LLastCtx: TInst := nil;
    var LChain: TChain := nil;

    var PutS :=
      procedure(const S: string)
      begin
        var B := Utf8Of(S);
        if Length(B) > 0 then
        begin
          LOut.WriteBuffer(B[0], Length(B));
        end;
      end;

    var PutB :=
      procedure(const B: TBytes)
      begin
        if Length(B) > 0 then
        begin
          LOut.WriteBuffer(B[0], Length(B));
        end;
      end;

    PutS('<' + P + 'sheetData>');
    for var LRow in ASheet.OutRows do
    begin
      if LRow.Tpl = nil then
      begin
        PutS('<' + P + 'row r="' + IntToStr(LRow.No) + '" hidden="1"/>');
        Continue;
      end;

      var LTpl := LRow.Tpl;
      if Length(LTpl.Cells) = 0 then
      begin
        PutS('<' + P + 'row r="' + IntToStr(LRow.No) + '"' + LTpl.Attrs + '/>');
        Continue;
      end;

      PutS('<' + P + 'row r="' + IntToStr(LRow.No) + '"' + LTpl.Attrs + '>');
      var LNo := IntToStr(LRow.No);
      for var I := 0 to High(LTpl.Cells) do
      begin
        var LCell := LTpl.Cells[I];
        case LCell.Kind of
          ckRaw:
            begin
              PutB(LCell.Head);
              if LCell.HasRef then
              begin
                PutS(ColLetters(LCell.Col) + LNo);
                PutB(LCell.Tail);
              end;
            end;
          ckText:
            PutS(LRow.Values[I]);
          ckFormula:
            begin
              if LRow.Ctx <> LLastCtx then
              begin
                LLastCtx := LRow.Ctx;
                LChain := ChainOf(LRow.Ctx);
              end;

              var LFAttrs := LCell.FAttrs;
              if LCell.IsArray and (LCell.ArrayRef <> '') then
              begin
                var LArea: TArea;
                var LRef := LCell.ArrayRef;
                if ParseArea(LRef, LArea) then
                begin
                  LArea.R1 := ASheet.MapRef(LArea.R1, False, False, LChain, LTpl.Row, LRow.No);
                  LArea.R2 := ASheet.MapRef(LArea.R2, False, False, LChain, LTpl.Row, LRow.No);
                  LRef := FormatArea(LArea);
                end;

                LFAttrs := LFAttrs + ' ref="' + LRef + '"';
              end;

              var LText := MapFormula(LCell.Formula, ASheet, LChain, LTpl.Row, LRow.No);
              PutS('<' + P + 'c r="' + ColLetters(LCell.Col) + LNo + '"' + LCell.Attrs + '><' + P + 'f' + LFAttrs +
                '>' + XmlEscape(LText) + '</' + P + 'f></' + P + 'c>');
            end;
        end;
      end;

      PutS('</' + P + 'row>');
    end;

    PutS('</' + P + 'sheetData>');
    Result := Copy(LOut.Bytes, 0, LOut.Size);
  finally
    LOut.Free;
  end;
end;

function TReportJob.RewriteSheet(ASheet: TSheetTpl): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(ASheet.Raw);
  try
    var LData := R.Data;
    var LInRowBreaks := False;
    var LInExt := 0;
    var LOrig := '';
    var LTag := '';
    while R.Next <> xtEof do
    begin
      if R.Token = xtEnd then
      begin
        if R.NameIs('rowBreaks') then
        begin
          LInRowBreaks := False;
        end;

        if (LInExt > 0) and (R.Depth = LInExt) then
        begin
          LInExt := 0;
        end;

        Continue;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if (R.Depth = 2) and R.NameIs('sheetData') then
      begin
        var LStart := R.TokenStart;
        R.Skip;
        LEdits.Put(LStart, R.TokenEnd, BuildSheetData(ASheet));
        Continue;
      end;

      if (R.Depth = 2) and R.NameIs('extLst') then
      begin
        LInExt := R.Depth;
        Continue;
      end;

      if (R.Depth = 2) and R.NameIs('mergeCells') then
      begin
        var LStart := R.TokenStart;
        var LPfx := R.Prefix;
        var LAreas := TList<TArea>.Create;
        try
          var LDepth := R.Depth;
          if not R.SelfClosing then
          begin
            while R.Next <> xtEof do
            begin
              if (R.Token = xtEnd) and (R.Depth = LDepth) then
              begin
                Break;
              end;

              if (R.Token = xtStart) and R.NameIs('mergeCell') then
              begin
                var LArea: TArea;
                if ParseArea(R.Attr('ref'), LArea) then
                begin
                  LArea.Single := False;
                  MapAreaTo(ASheet, LArea, True, LAreas);
                end;
              end;
            end;
          end
          else
          begin
            R.Next;
          end;

          var SB := TStringBuilder.Create;
          try
            SB.Append('<' + LPfx + 'mergeCells count="' + IntToStr(LAreas.Count) + '">');
            for var LArea in LAreas do
            begin
              SB.Append('<' + LPfx + 'mergeCell ref="' + FormatArea(LArea) + '"/>');
            end;

            SB.Append('</' + LPfx + 'mergeCells>');
            if LAreas.Count = 0 then
            begin
              SB.Clear;
            end;

            LEdits.Put(LStart, R.TokenEnd, SB.ToString);
          finally
            SB.Free;
          end;
        finally
          LAreas.Free;
        end;

        Continue;
      end;

      LOrig := TextOf(LData, R.TokenStart, R.TokenEnd);
      LTag := LOrig;
      var LValue: string;
      var LArea: TArea;
      if R.NameIs('dimension') or R.NameIs('autoFilter') or R.NameIs('sortState') or R.NameIs('sortCondition') or
        R.NameIs('hyperlink') then
      begin
        if R.TryAttr('ref', LValue) and ParseArea(LValue, LArea) then
        begin
          LTag := SetAttr(LTag, 'ref', MapSqref(ASheet, LValue, False, False));
        end;
      end
      else
      begin
        if R.NameIs('pane') then
        begin
          if R.TryAttr('topLeftCell', LValue) then
          begin
            LTag := SetAttr(LTag, 'topLeftCell', MapSqref(ASheet, LValue, False, False));
          end;
        end
        else
        begin
          if R.NameIs('selection') then
          begin
            if R.TryAttr('activeCell', LValue) then
            begin
              LTag := SetAttr(LTag, 'activeCell', MapSqref(ASheet, LValue, False, False));
            end;

            if R.TryAttr('sqref', LValue) then
            begin
              LTag := SetAttr(LTag, 'sqref', MapSqref(ASheet, LValue, False, False));
            end;
          end
          else
          begin
            if R.NameIs('conditionalFormatting') or R.NameIs('dataValidation') then
            begin
              if R.TryAttr('sqref', LValue) then
              begin
                LTag := SetAttr(LTag, 'sqref', MapSqref(ASheet, LValue, True, True));
              end;
            end
            else
            begin
              if R.NameIs('protectedRange') or R.NameIs('ignoredError') then
              begin
                if R.TryAttr('sqref', LValue) then
                begin
                  LTag := SetAttr(LTag, 'sqref', MapSqref(ASheet, LValue, False, False));
                end;
              end
              else
              begin
                if R.NameIs('rowBreaks') then
                begin
                  LInRowBreaks := True;
                end
                else
                begin
                  if LInRowBreaks and R.NameIs('brk') then
                  begin
                    var LId := StrToIntDef(R.Attr('id'), 0);
                    if LId > 0 then
                    begin
                      LTag := SetAttr(LTag, 'id', IntToStr(ASheet.MapRow(LId, ASheet.RootChain, True)));
                    end;
                  end;
                end;
              end;
            end;
          end;
        end;
      end;

      if LTag <> LOrig then
      begin
        LEdits.Put(R.TokenStart, R.TokenEnd, LTag);
      end;

      var LIsFormula := R.NameIs('formula') or R.NameIs('formula1') or R.NameIs('formula2') or
        ((LInExt > 0) and R.NameIs('f'));
      var LIsSqref := (LInExt > 0) and R.NameIs('sqref');
      if (LIsFormula or LIsSqref) and not R.SelfClosing then
      begin
        var LStart := R.TokenEnd;
        var LText := R.ElementText;
        var LNew: string;
        if LIsFormula then
        begin
          LNew := MapFormula(LText, ASheet, ASheet.RootChain, 0, 0);
        end
        else
        begin
          LNew := MapSqref(ASheet, LText, True, True);
        end;

        LEdits.Put(LStart, R.TokenStart, XmlEscape(LNew));
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

function TReportJob.RewriteWorkbook(const AData: TBytes): TBytes;
const
  AFTER_CALC: array[0..8] of string = ('oleSize', 'customWorkbookViews', 'pivotCaches', 'smartTagPr',
    'smartTagTypes', 'webPublishing', 'fileRecoveryPr', 'webPublishObjects', 'extLst');
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    var LHasCalc := False;
    var LInsertAt := -1;
    var LPfx := '';
    while R.Next <> xtEof do
    begin
      if R.Token = xtEnd then
      begin
        if (R.Depth = 1) and (LInsertAt < 0) then
        begin
          LInsertAt := R.TokenStart;
        end;

        Continue;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.Depth = 1 then
      begin
        LPfx := R.Prefix;
        Continue;
      end;

      if (R.Depth = 2) and (LInsertAt < 0) then
      begin
        for var LName in AFTER_CALC do
        begin
          if R.NameIs(LName) then
          begin
            LInsertAt := R.TokenStart;
            Break;
          end;
        end;
      end;

      if (R.Depth = 2) and R.NameIs('calcPr') then
      begin
        LHasCalc := True;
        LEdits.Put(R.TokenStart, R.TokenEnd, SetAttr(TextOf(LData, R.TokenStart, R.TokenEnd), 'fullCalcOnLoad', '1'));
        Continue;
      end;

      if R.NameIs('definedName') and not R.SelfClosing then
      begin
        var LSheet: TSheetTpl := nil;
        var LLocal := StrToIntDef(R.Attr('localSheetId'), -1);
        if (LLocal >= 0) and (LLocal < FBook.SheetCount) then
        begin
          LSheet := SheetByName(FBook.Sheet(LLocal).Name);
        end;

        var LStart := R.TokenEnd;
        var LText := R.ElementText;
        var LChain: TChain := nil;
        if (LSheet <> nil) and (LSheet.RootInst <> nil) then
        begin
          LChain := LSheet.RootChain;
        end;

        var LNew := TransformFormula(LText,
          procedure(const ASheetName: string; AHasSheet: Boolean; var ARow: Integer; ARowAbs: Boolean;
            var ACol: Integer; AColAbs: Boolean; AIsEnd: Boolean)
          begin
            if ARow = 0 then
            begin
              Exit;
            end;

            var LTarget := LSheet;
            if AHasSheet then
            begin
              LTarget := SheetByName(ASheetName);
            end;

            if (LTarget <> nil) and (LTarget.RootInst <> nil) then
            begin
              ARow := LTarget.MapRow(ARow, LTarget.RootChain, AIsEnd);
            end;
          end);
        if LNew <> LText then
        begin
          LEdits.Put(LStart, R.TokenStart, XmlEscape(LNew));
        end;
      end;
    end;

    if not LHasCalc and (LInsertAt >= 0) then
    begin
      LEdits.Put(LInsertAt, LInsertAt, '<' + LPfx + 'calcPr fullCalcOnLoad="1"/>');
    end;

    LEdits.Sort(TComparer<TEdit>.Construct(
      function(const A, B: TEdit): Integer
      begin
        Result := A.S - B.S;
      end));
    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

function TReportJob.RewriteDrawing(ASheet: TSheetTpl; const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    var LAnchorDepth := 0;
    var LIsTo := False;
    while R.Next <> xtEof do
    begin
      if R.Token = xtEnd then
      begin
        if (LAnchorDepth > 0) and (R.Depth = LAnchorDepth) then
        begin
          LAnchorDepth := 0;
        end;

        Continue;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if (LAnchorDepth = 0) and (R.NameIs('from') or R.NameIs('to')) then
      begin
        LAnchorDepth := R.Depth;
        LIsTo := R.NameIs('to');
        Continue;
      end;

      if (LAnchorDepth > 0) and R.NameIs('row') and not R.SelfClosing then
      begin
        var LStart := R.TokenEnd;
        var LRow := StrToIntDef(Trim(R.ElementText), -1);
        if LRow >= 0 then
        begin
          var LNew := ASheet.MapRow(LRow + 1, ASheet.RootChain, LIsTo) - 1;
          LEdits.Put(LStart, R.TokenStart, IntToStr(LNew));
        end;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

function TReportJob.RewriteTable(ASheet: TSheetTpl; const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    while R.Next <> xtEof do
    begin
      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.NameIs('table') or R.NameIs('autoFilter') or R.NameIs('sortState') or R.NameIs('sortCondition') then
      begin
        var LRef: string;
        if R.TryAttr('ref', LRef) then
        begin
          LEdits.Put(R.TokenStart, R.TokenEnd, SetAttr(TextOf(LData, R.TokenStart, R.TokenEnd), 'ref',
            MapSqref(ASheet, LRef, False, False)));
        end;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

// 메모가 달린 서식 셀이 결과에서 놓일 행들. 밴드 안이면 그 밴드의 항목마다 하나씩.
function CommentTargets(ASheet: TSheetTpl; ARow: Integer; AReplicate: Boolean): TArray<Integer>;
begin
  var LPath := ASheet.BandPath(ARow);
  if AReplicate and (Length(LPath) > 0) and (LPath[High(LPath)].AllInsts.Count > 0) then
  begin
    var LInsts := LPath[High(LPath)].AllInsts;
    SetLength(Result, LInsts.Count);
    for var I := 0 to LInsts.Count - 1 do
    begin
      Result[I] := ASheet.MapRow(ARow, ChainOf(LInsts[I]), False);
    end;

    Exit;
  end;

  Result := [ASheet.MapRow(ARow, ASheet.RootChain, False)];
end;

function CellKey(ARow, ACol: Integer): Int64; inline;
begin
  Result := (Int64(ARow) shl 14) or ACol;
end;

// 스레드 메모가 달린 셀을 모은다 — 옛 메모 쪽 작성자가 "tc={id}" 인 것.
procedure TReportJob.CollectThreaded(ASheet: TSheetTpl);
begin
  var LRels := FBook.ReadRels(ASheet.Part);
  try
    for var LRel in LRels.Values do
    begin
      var LData: TBytes;
      if not LRel.Value.EndsWith('/comments') or not FBook.TryReadPart(LRel.Key, LData) then
      begin
        Continue;
      end;

      var LAuthors := TList<string>.Create;
      var R := TXmlReader.Create(LData);
      try
        while R.Next <> xtEof do
        begin
          if (R.Token <> xtStart) or R.SelfClosing then
          begin
            Continue;
          end;

          if R.NameIs('author') then
          begin
            LAuthors.Add(R.ElementText);
          end
          else
          begin
            if R.NameIs('comment') then
            begin
              var LId := StrToIntDef(R.Attr('authorId'), -1);
              var LRow, LCol: Integer;
              if (LId >= 0) and (LId < LAuthors.Count) and LAuthors[LId].StartsWith('tc=') and
                XlsxParseRef(R.Attr('ref').Replace('$', ''), LRow, LCol) then
              begin
                ASheet.Threaded.AddOrSetValue(CellKey(LRow, LCol), True);
              end;
            end;
          end;
        end;
      finally
        R.Free;
        LAuthors.Free;
      end;
    end;
  finally
    LRels.Free;
  end;
end;

// 메모(옛 메모·스레드 메모)의 ref 를 옮긴다. 밴드 안 셀의 옛 메모는 항목마다 복제한다.
// 주의: 스레드 메모는 id·답글(parentId)·작성자(tc=)로 서로 묶여 있어 복제하지 않고 첫 항목에만 둔다.
function TReportJob.RewriteComments(ASheet: TSheetTpl; const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    while R.Next <> xtEof do
    begin
      if R.Token <> xtStart then
      begin
        Continue;
      end;

      var LIsLegacy := R.NameIs('comment');
      if not LIsLegacy and not R.NameIs('threadedComment') then
      begin
        Continue;
      end;

      var LRef := R.Attr('ref');
      var LRow, LCol: Integer;
      if not XlsxParseRef(LRef.Replace('$', ''), LRow, LCol) then
      begin
        Continue;
      end;

      var LStart := R.TokenStart;
      var LTag := TextOf(LData, R.TokenStart, R.TokenEnd);
      var LTagLen := Length(LTag);
      R.Skip;
      var LElem := TextOf(LData, LStart, R.TokenEnd);
      var LTargets := CommentTargets(ASheet, LRow, LIsLegacy and not ASheet.Threaded.ContainsKey(CellKey(LRow, LCol)));
      var SB := TStringBuilder.Create;
      try
        for var LTarget in LTargets do
        begin
          SB.Append(SetAttr(LTag, 'ref', ColLetters(LCol) + IntToStr(LTarget))).Append(Copy(LElem, LTagLen + 1, MaxInt));
        end;

        LEdits.Put(LStart, R.TokenEnd, SB.ToString);
      finally
        SB.Free;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

// 메모 상자(VML 도형)마다 x:Row(0부터)를 셀을 따라 옮기고, x:Anchor 의 위·아래 행을 같은 만큼 민다.
// 주의: 옛 VML 은 짝 없는 태그가 섞여 XML 리더로 읽지 않는다. 바이트를 그대로 지키려고 Latin-1 로 읽고 쓴다.
function TReportJob.RewriteVml(ASheet: TSheetTpl; const AData: TBytes): TBytes;

  // ATag 의 여는·닫는 태그 사이 글자. 없으면 False. AFrom 부터 찾고, 내용 시작·끝(닫는 태그 앞)을 돌려준다.
  function Inner(const S, ATag: string; AFrom, ALimit: Integer; out AStart, AEnd: Integer): Boolean;
  begin
    AStart := Pos('<' + ATag + '>', S, AFrom);
    Result := (AStart > 0) and (AStart < ALimit);
    if not Result then
    begin
      Exit;
    end;

    Inc(AStart, Length(ATag) + 2);
    AEnd := Pos('</' + ATag + '>', S, AStart);
    Result := (AEnd > 0) and (AEnd < ALimit);
  end;

begin
  var LEnc := TEncoding.GetEncoding(28591);
  try
    var S := LEnc.GetString(AData);
    var SB := TStringBuilder.Create(Length(S) + 64);
    try
      var LChanged := False;
      // 새 도형 번호는 문서 안의 가장 큰 _x0000_sN 다음부터
      var LNextId := 1024;
      var LHit := Pos('_x0000_s', S);
      while LHit > 0 do
      begin
        var J := LHit + 8;
        while (J <= Length(S)) and CharInSet(S[J], ['0'..'9']) do
        begin
          Inc(J);
        end;

        LNextId := Max(LNextId, StrToIntDef(Copy(S, LHit + 8, J - LHit - 8), 0));
        LHit := Pos('_x0000_s', S, J);
      end;

      var I := 1;
      while True do
      begin
        var LShape := Pos('<v:shape ', S, I);
        var LClose := 0;
        if LShape > 0 then
        begin
          LClose := Pos('</v:shape>', S, LShape);
        end;

        if LClose = 0 then
        begin
          SB.Append(Copy(S, I, MaxInt));
          Break;
        end;

        Inc(LClose, Length('</v:shape>'));
        SB.Append(Copy(S, I, LShape - I));
        var LText := Copy(S, LShape, LClose - LShape);
        I := LClose;
        var LRowStart, LRowEnd: Integer;
        var LOld := -1;
        if Inner(LText, 'x:Row', 1, MaxInt, LRowStart, LRowEnd) then
        begin
          LOld := StrToIntDef(Trim(Copy(LText, LRowStart, LRowEnd - LRowStart)), -1);
        end;

        if LOld < 0 then
        begin
          SB.Append(LText);
          Continue;
        end;

        var LColStart, LColEnd: Integer;
        var LCol := 0;
        if Inner(LText, 'x:Column', 1, MaxInt, LColStart, LColEnd) then
        begin
          LCol := StrToIntDef(Trim(Copy(LText, LColStart, LColEnd - LColStart)), -1) + 1;
        end;

        var LTargets := CommentTargets(ASheet, LOld + 1, (LCol > 0) and
          not ASheet.Threaded.ContainsKey(CellKey(LOld + 1, LCol)));
        var LOrigId := '';
        var LIdStart := Pos(' id="', LText);
        if LIdStart > 0 then
        begin
          LOrigId := Copy(LText, LIdStart + 5, Pos('"', LText, LIdStart + 5) - LIdStart - 5);
        end;

        for var K := 0 to High(LTargets) do
        begin
          var LDelta := LTargets[K] - 1 - LOld;
          var LCopy := LText;
          if LDelta <> 0 then
          begin
            LChanged := True;
            LCopy := Copy(LCopy, 1, LRowStart - 1) + IntToStr(LOld + LDelta) + Copy(LCopy, LRowEnd, MaxInt);
            var LAnStart, LAnEnd: Integer;
            if Inner(LCopy, 'x:Anchor', 1, MaxInt, LAnStart, LAnEnd) then
            begin
              var LParts := Copy(LCopy, LAnStart, LAnEnd - LAnStart).Split([',']);
              if Length(LParts) = 8 then
              begin
                for var J in [2, 6] do
                begin
                  LParts[J] := ' ' + IntToStr(Max(0, StrToIntDef(Trim(LParts[J]), 0) + LDelta));
                end;

                LCopy := Copy(LCopy, 1, LAnStart - 1) + string.Join(',', LParts) + Copy(LCopy, LAnEnd, MaxInt);
              end;
            end;
          end;

          // 복제한 상자는 도형 번호를 새로 받는다(id·o:spid).
          if (K > 0) and (LOrigId <> '') then
          begin
            Inc(LNextId);
            LCopy := LCopy.Replace('"' + LOrigId + '"', '"_x0000_s' + IntToStr(LNextId) + '"');
          end;

          SB.Append(LCopy);
        end;
      end;

      if not LChanged then
      begin
        Exit(AData);
      end;

      Result := LEnc.GetBytes(SB.ToString);
    finally
      SB.Free;
    end;
  finally
    LEnc.Free;
  end;
end;

function TReportJob.RewriteChart(const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    // 계열 값이 밴드 안의 셀 하나를 가리키면 항목 전체로 펼친다. 계열 이름(c:tx)은 이름이라 펼치지 않는다.
    var LInTx := 0;
    while R.Next <> xtEof do
    begin
      if R.NameIs('tx') then
      begin
        if (R.Token = xtStart) and not R.SelfClosing then
        begin
          Inc(LInTx);
        end
        else
        begin
          if (R.Token = xtEnd) and (LInTx > 0) then
          begin
            Dec(LInTx);
          end;
        end;

        Continue;
      end;

      if (R.Token = xtStart) and R.NameIs('f') and not R.SelfClosing then
      begin
        var LStart := R.TokenEnd;
        var LText := R.ElementText;
        var LNew := TransformFormula(LText,
          procedure(const ASheetName: string; AHasSheet: Boolean; var ARow: Integer; ARowAbs: Boolean;
            var ACol: Integer; AColAbs: Boolean; AIsEnd: Boolean)
          begin
            if (ARow = 0) or not AHasSheet then
            begin
              Exit;
            end;

            var LSheet := SheetByName(ASheetName);
            if (LSheet <> nil) and (LSheet.RootInst <> nil) then
            begin
              ARow := LSheet.MapRow(ARow, LSheet.RootChain, AIsEnd);
            end;
          end, LInTx = 0);
        if LNew <> LText then
        begin
          LEdits.Put(LStart, R.TokenStart, XmlEscape(LNew));
        end;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

function TReportJob.RewritePivotCache(const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    while R.Next <> xtEof do
    begin
      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if (R.Depth = 1) and R.NameIs('pivotCacheDefinition') then
      begin
        // 원본이 늘었으니 엑셀이 열 때 피벗을 새로 고치게 한다.
        LEdits.Put(R.TokenStart, R.TokenEnd, SetAttr(TextOf(LData, R.TokenStart, R.TokenEnd), 'refreshOnLoad', '1'));
        Continue;
      end;

      if R.NameIs('worksheetSource') then
      begin
        var LSheet := SheetByName(R.Attr('sheet'));
        var LRef: string;
        if (LSheet <> nil) and (LSheet.RootInst <> nil) and R.TryAttr('ref', LRef) then
        begin
          LEdits.Put(R.TokenStart, R.TokenEnd, SetAttr(TextOf(LData, R.TokenStart, R.TokenEnd), 'ref',
            MapSqref(LSheet, LRef, False, False)));
        end;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

function TReportJob.RewriteStyles(const AData: TBytes): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    while R.Next <> xtEof do
    begin
      if (R.Token = xtStart) and R.NameIs('cellXfs') then
      begin
        LEdits.Put(R.TokenStart, R.TokenEnd, SetAttr(TextOf(LData, R.TokenStart, R.TokenEnd), 'count',
          IntToStr(FXfs.Count)));
        R.Skip;
        var LAdd := '';
        for var I := FXfBase to FXfs.Count - 1 do
        begin
          LAdd := LAdd + FXfs[I];
        end;

        LEdits.Put(R.TokenStart, R.TokenStart, LAdd);
        Break;
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

// 이 이름의 요소 가운데 속성 값이 AValueEnd 로 끝나는 것을 뺀다(계산 체인을 걷을 때).
function RemoveElements(const AData: TBytes; const ALocal, AAttr, AValueEnd: string): TBytes;
begin
  var LEdits := TEdits.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    while R.Next <> xtEof do
    begin
      if (R.Token = xtStart) and R.NameIs(ALocal) and R.Attr(AAttr).ToLower.EndsWith(AValueEnd.ToLower) then
      begin
        var LStart := R.TokenStart;
        R.Skip;
        LEdits.Put(LStart, R.TokenEnd, '');
      end;
    end;

    Result := LEdits.Apply(LData);
  finally
    R.Free;
    LEdits.Free;
  end;
end;

procedure TReportJob.WriteOutput(const AOutputPath: string; AParts: TDictionary<string, TBytes>;
  ARemoved: TList<string>);
begin
  var LTemp := AOutputPath + '.' + IntToHex(GetCurrentThreadId, 1) + '.tmp';
  var LWritten := TDictionary<string, Boolean>.Create;
  try
    try
      var LZip := TZipFile.Create;
      try
        LZip.Open(LTemp, zmWrite);
        for var LName in FBook.PartNames do
        begin
          var LKey := NormPart(LName);
          LWritten.AddOrSetValue(LKey, True);
          if ARemoved.Contains(LKey) then
          begin
            Continue;
          end;

          var LData: TBytes;
          if not AParts.TryGetValue(LKey, LData) then
          begin
            FBook.TryReadPart(LName, LData);
          end;

          LZip.Add(LData, LName, zcDeflate);
        end;

        // 생성 중 새로 만든 부품(그림·그리기·관계)
        for var LPair in AParts do
        begin
          if not LWritten.ContainsKey(LPair.Key) and not ARemoved.Contains(LPair.Key) then
          begin
            LZip.Add(LPair.Value, LPair.Key, zcDeflate);
          end;
        end;

        LZip.Close;
      finally
        LZip.Free;
      end;

      if not MoveFileEx(PChar(LTemp), PChar(AOutputPath), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
      begin
        RaiseLastOSError;
      end;
    except
      on E: Exception do
      begin
        if TFile.Exists(LTemp) then
        begin
          TFile.Delete(LTemp);
        end;

        raise EXLReportException.Create(xreOutputSaveFailed, Format(SXLRSaveFailed, [AOutputPath, E.Message]));
      end;
    end;
  finally
    LWritten.Free;
  end;
end;

const
  NS_XDR = 'http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing';
  NS_A = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  NS_DOCREL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  NS_PKGREL = 'http://schemas.openxmlformats.org/package/2006/relationships';
  EMU_PER_PX = 9525;
  EMU_PER_PT = 12700;

function RelsPathOf(const APart: string): string;
begin
  var LSlash := LastDelimiter('/', APart);
  Result := Copy(APart, 1, LSlash) + '_rels/' + Copy(APart, LSlash + 1, MaxInt) + '.rels';
end;

// AFrom 부품에서 ATo 부품을 가리키는 상대 경로.
function RelTarget(const AFrom, ATo: string): string;
begin
  var LFrom := Copy(AFrom, 1, LastDelimiter('/', AFrom) - 1).Split(['/']);
  var LTo := ATo.Split(['/']);
  var K := 0;
  while (K < Length(LFrom)) and (K < High(LTo)) and SameText(LFrom[K], LTo[K]) do
  begin
    Inc(K);
  end;

  Result := '';
  for var I := K to High(LFrom) do
  begin
    Result := Result + '../';
  end;

  for var I := K to High(LTo) do
  begin
    Result := Result + LTo[I];
    if I < High(LTo) then
    begin
      Result := Result + '/';
    end;
  end;
end;

// 글자 끝에서부터 ASub 의 자리(1부터). 없으면 0.
function LastPos(const ASub, S: string): Integer;
begin
  Result := S.LastIndexOf(ASub) + 1;
end;

function TReportJob.CurrentPart(AParts: TDictionary<string, TBytes>; const AName: string): TBytes;
begin
  if not AParts.TryGetValue(NormPart(AName), Result) then
  begin
    if not FBook.TryReadPart(AName, Result) then
    begin
      Result := nil;
    end;
  end;
end;

function TReportJob.NewPartName(AParts: TDictionary<string, TBytes>; const APrefix, AExt: string): string;
begin
  var N := 1;
  repeat
    Result := APrefix + IntToStr(N) + '.' + AExt;
    Inc(N);
  until not FPartNames.ContainsKey(NormPart(Result)) and not AParts.ContainsKey(NormPart(Result));
  FPartNames.Add(NormPart(Result), True);
end;

// 관계 부품에 관계 하나를 더하고 그 Id 를 돌려준다. 관계 부품이 없으면 만든다.
function TReportJob.AddRel(AParts: TDictionary<string, TBytes>; const AOwner, AType, ATarget: string): string;
begin
  var LPath := RelsPathOf(AOwner);
  var LData := CurrentPart(AParts, LPath);
  var S: string;
  if LData = nil then
  begin
    S := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + #13#10 + '<Relationships xmlns="' + NS_PKGREL +
      '"></Relationships>';
  end
  else
  begin
    S := TEncoding.UTF8.GetString(LData);
  end;

  var N := 1;
  repeat
    Result := 'rIdXlr' + IntToStr(N);
    Inc(N);
  until Pos('Id="' + Result + '"', S) = 0;

  var LAt := LastPos('</', S);
  if Copy(S, LAt, MaxInt).StartsWith('</Relationships') then
  begin
    Insert('<Relationship Id="' + Result + '" Type="' + AType + '" Target="' + XmlEscape(ATarget, True) + '"/>', S,
      LAt);
  end
  else
  begin
    // 빈 요소(<Relationships .../>)
    LAt := LastPos('/>', S);
    S := Copy(S, 1, LAt - 1) + '><Relationship Id="' + Result + '" Type="' + AType + '" Target="' +
      XmlEscape(ATarget, True) + '"/></Relationships>' + Copy(S, LAt + 2, MaxInt);
  end;

  AParts.AddOrSetValue(NormPart(LPath), TEncoding.UTF8.GetBytes(S));
end;

// 그림 자리표시자마다 그림을 셀(병합이면 병합 영역) 안에 비율을 지켜 가운데 맞춰 놓는다.
procedure TReportJob.PlacePictures(ASheet: TSheetTpl; AParts: TDictionary<string, TBytes>);
begin
  // 시트의 기본 행 높이·열 너비, 열 너비, 병합
  var LDefRowPt: Double := 15;
  var LMdw := XlsxDigitWidth(XlsxDefaultFont(FBook));
  var LDefColPx := XlsxDefaultColumnPixels(LMdw);
  var LCols := TList<TArea>.Create;   // R1=min, R2=max 열, C1=너비 px
  var LMerges := TList<TArea>.Create;
  var LRowPt := TDictionary<Integer, Double>.Create;
  var LMediaRel := TDictionary<string, string>.Create;
  try
    var WidthPx :=
      function(const AText: string): Integer
      begin
        Result := XlsxWidthToPixels(StrToFloatDef(AText, 0, TFormatSettings.Invariant), LMdw);
      end;

    var R := TXmlReader.Create(ASheet.Raw);
    try
      while R.Next <> xtEof do
      begin
        if R.Token <> xtStart then
        begin
          Continue;
        end;

        if R.NameIs('sheetFormatPr') then
        begin
          LDefRowPt := StrToFloatDef(R.Attr('defaultRowHeight'), 15, TFormatSettings.Invariant);
          if R.Attr('defaultColWidth') <> '' then
          begin
            LDefColPx := WidthPx(R.Attr('defaultColWidth'));
          end
          else
          begin
            LDefColPx := XlsxDefaultColumnPixels(LMdw, StrToIntDef(R.Attr('baseColWidth'), 8));
          end;
        end
        else
        begin
          if R.NameIs('col') then
          begin
            var LCol := Default(TArea);
            LCol.R1 := StrToIntDef(R.Attr('min'), 0);
            LCol.R2 := StrToIntDef(R.Attr('max'), LCol.R1);
            LCol.C1 := LDefColPx;
            if R.Attr('width') <> '' then
            begin
              LCol.C1 := WidthPx(R.Attr('width'));
            end;

            if (R.Attr('hidden') = '1') or SameText(R.Attr('hidden'), 'true') then
            begin
              LCol.C1 := 0;
            end;

            LCols.Add(LCol);
          end
          else
          begin
            var LArea: TArea;
            if R.NameIs('mergeCell') and ParseArea(R.Attr('ref'), LArea) then
            begin
              LMerges.Add(LArea);
            end;
          end;
        end;
      end;
    finally
      R.Free;
    end;

    for var LRow in ASheet.OutRows do
    begin
      var LPt := LDefRowPt;
      if LRow.Tpl = nil then
      begin
        LPt := 0;
      end
      else
      begin
        var LHidden := AttrValue(LRow.Tpl.Attrs, 'hidden');
        if (LHidden = '1') or SameText(LHidden, 'true') then
        begin
          LPt := 0;
        end
        else
        begin
          LPt := StrToFloatDef(AttrValue(LRow.Tpl.Attrs, 'ht'), LDefRowPt, TFormatSettings.Invariant);
        end;
      end;

      LRowPt.AddOrSetValue(LRow.No, LPt);
    end;

    var ColEmu :=
      function(ACol: Integer): Int64
      begin
        Result := Int64(LDefColPx) * EMU_PER_PX;
        for var LCol in LCols do
        begin
          if (ACol >= LCol.R1) and (ACol <= LCol.R2) then
          begin
            Exit(Int64(LCol.C1) * EMU_PER_PX);
          end;
        end;
      end;

    var RowEmu :=
      function(ARow: Integer): Int64
      begin
        var LPt: Double;
        if not LRowPt.TryGetValue(ARow, LPt) then
        begin
          LPt := LDefRowPt;
        end;

        Result := Round(LPt * EMU_PER_PT);
      end;

    // 위치 APos(EMU)가 든 칸과 그 칸 안의 거리
    var Walk :=
      procedure(const ASizes: TArray<Int64>; APos: Int64; out AIndex: Integer; out AOff: Int64)
      begin
        AIndex := 0;
        AOff := APos;
        while (AIndex < High(ASizes)) and (AOff >= ASizes[AIndex]) do
        begin
          Dec(AOff, ASizes[AIndex]);
          Inc(AIndex);
        end;

        AOff := Max(0, Min(AOff, ASizes[AIndex]));
      end;

    // 그림을 넣을 그리기 부품 — 시트에 있으면 그것, 없으면 새로 만든다.
    var LDrawing := '';
    var LRels := FBook.ReadRels(ASheet.Part);
    try
      for var LRel in LRels.Values do
      begin
        if LRel.Value.EndsWith('/drawing') then
        begin
          LDrawing := LRel.Key;
          Break;
        end;
      end;
    finally
      LRels.Free;
    end;

    var LText: string;
    if LDrawing = '' then
    begin
      LDrawing := NewPartName(AParts, 'xl/drawings/drawing', 'xml');
      FTypes.Add('<Override PartName="/' + LDrawing +
        '" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>');
      LText := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + #13#10 + '<xdr:wsDr xmlns:xdr="' + NS_XDR +
        '" xmlns:a="' + NS_A + '"></xdr:wsDr>';
      var LId := AddRel(AParts, ASheet.Part, NS_DOCREL + '/drawing', RelTarget(ASheet.Part, LDrawing));

      // <drawing> 은 정해진 자리(뒤따르는 요소들 앞)에 들어가야 한다.
      var LKey := NormPart(ASheet.Part);
      var S := TEncoding.UTF8.GetString(AParts[LKey]);
      var P := ASheet.Pfx;
      var LAt := 0;
      for var LName in ['legacyDrawing', 'legacyDrawingHF', 'drawingHF', 'picture', 'oleObjects', 'controls',
        'webPublishItems', 'tableParts', 'extLst'] do
      begin
        var LFrom := 1;
        repeat
          var LHit := Pos('<' + P + LName, S, LFrom);
          if LHit = 0 then
          begin
            Break;
          end;

          var LNext := S[LHit + Length(P) + Length(LName) + 1];
          if CharInSet(LNext, [' ', '>', '/', #9, #13, #10]) then
          begin
            if (LAt = 0) or (LHit < LAt) then
            begin
              LAt := LHit;
            end;

            Break;
          end;

          LFrom := LHit + 1;
        until False;
      end;

      if LAt = 0 then
      begin
        LAt := LastPos('</', S);
      end;

      Insert('<' + P + 'drawing xmlns:r="' + NS_DOCREL + '" r:id="' + LId + '"/>', S, LAt);
      AParts.AddOrSetValue(LKey, TEncoding.UTF8.GetBytes(S));
    end
    else
    begin
      LText := TEncoding.UTF8.GetString(CurrentPart(AParts, LDrawing));
    end;

    // 그리기 부품 안에서 겹치지 않을 도형 번호
    var LShapeId := 0;
    var LFrom := 1;
    repeat
      var LHit := Pos(' id="', LText, LFrom);
      if LHit = 0 then
      begin
        Break;
      end;

      var LEnd := Pos('"', LText, LHit + 5);
      LShapeId := Max(LShapeId, StrToIntDef(Copy(LText, LHit + 5, LEnd - LHit - 5), 0));
      LFrom := LHit + 5;
    until False;

    var SB := TStringBuilder.Create;
    try
      for var LPic in ASheet.Pics do
      begin
        var LExt: string;
        var LW, LH: Integer;
        ImageInfo(LPic.Data, LExt, LW, LH);
        var LRowSpan := 1;
        var LColSpan := 1;
        for var LArea in LMerges do
        begin
          if (LArea.R1 = LPic.TplRow) and (LArea.C1 = LPic.Col) then
          begin
            LRowSpan := LArea.R2 - LArea.R1 + 1;
            LColSpan := LArea.C2 - LArea.C1 + 1;
            Break;
          end;
        end;

        var LColSizes: TArray<Int64>;
        var LRowSizes: TArray<Int64>;
        SetLength(LColSizes, LColSpan);
        SetLength(LRowSizes, LRowSpan);
        var LBoxW: Int64 := 0;
        var LBoxH: Int64 := 0;
        for var I := 0 to LColSpan - 1 do
        begin
          LColSizes[I] := ColEmu(LPic.Col + I);
          Inc(LBoxW, LColSizes[I]);
        end;

        for var I := 0 to LRowSpan - 1 do
        begin
          LRowSizes[I] := RowEmu(LPic.OutRow + I);
          Inc(LBoxH, LRowSizes[I]);
        end;

        var LPad: Int64 := 2 * EMU_PER_PX;
        if (LBoxW <= 2 * LPad) or (LBoxH <= 2 * LPad) then
        begin
          Continue;
        end;

        var LScale := Min((LBoxW - 2 * LPad) / (Int64(LW) * EMU_PER_PX), (LBoxH - 2 * LPad) / (Int64(LH) * EMU_PER_PX));
        var LPicW: Int64 := Max(1, Round(Int64(LW) * EMU_PER_PX * LScale));
        var LPicH: Int64 := Max(1, Round(Int64(LH) * EMU_PER_PX * LScale));
        var LX := (LBoxW - LPicW) div 2;
        var LY := (LBoxH - LPicH) div 2;
        var C1, C2, R1, R2: Integer;
        var LCo1, LCo2, LRo1, LRo2: Int64;
        Walk(LColSizes, LX, C1, LCo1);
        Walk(LColSizes, LX + LPicW, C2, LCo2);
        Walk(LRowSizes, LY, R1, LRo1);
        Walk(LRowSizes, LY + LPicH, R2, LRo2);

        // 같은 그림은 부품 하나를 함께 쓴다.
        var LKey := LExt + ':' + THashIO.DigestHex(daSHA256, LPic.Data);
        var LMedia: string;
        if not FMedia.TryGetValue(LKey, LMedia) then
        begin
          LMedia := NewPartName(AParts, 'xl/media/xlreport', LExt);
          FMedia.Add(LKey, LMedia);
          AParts.AddOrSetValue(NormPart(LMedia), LPic.Data);
          FTypes.Add('<Default Extension="' + LExt + '" ContentType="image/' + LExt + '"/>');
        end;

        var LRelId: string;
        if not LMediaRel.TryGetValue(LMedia, LRelId) then
        begin
          LRelId := AddRel(AParts, LDrawing, NS_DOCREL + '/image', RelTarget(LDrawing, LMedia));
          LMediaRel.Add(LMedia, LRelId);
        end;

        Inc(LShapeId);
        SB.Append('<xdr:twoCellAnchor editAs="oneCell" xmlns:xdr="').Append(NS_XDR).Append('" xmlns:a="').Append(NS_A)
          .Append('" xmlns:r="').Append(NS_DOCREL).Append('"><xdr:from><xdr:col>').Append(LPic.Col - 1 + C1)
          .Append('</xdr:col><xdr:colOff>').Append(LCo1).Append('</xdr:colOff><xdr:row>').Append(LPic.OutRow - 1 + R1)
          .Append('</xdr:row><xdr:rowOff>').Append(LRo1).Append('</xdr:rowOff></xdr:from><xdr:to><xdr:col>')
          .Append(LPic.Col - 1 + C2).Append('</xdr:col><xdr:colOff>').Append(LCo2).Append('</xdr:colOff><xdr:row>')
          .Append(LPic.OutRow - 1 + R2).Append('</xdr:row><xdr:rowOff>').Append(LRo2)
          .Append('</xdr:rowOff></xdr:to><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="').Append(LShapeId)
          .Append('" name="Picture ').Append(LShapeId)
          .Append('"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill>')
          .Append('<a:blip r:embed="').Append(LRelId).Append('"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>')
          .Append('<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="').Append(LPicW).Append('" cy="').Append(LPicH)
          .Append('"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/>')
          .Append('</xdr:twoCellAnchor>');
      end;

      var LAt := LastPos('</', LText);
      Insert(SB.ToString, LText, LAt);
      AParts.AddOrSetValue(NormPart(LDrawing), TEncoding.UTF8.GetBytes(LText));
    finally
      SB.Free;
    end;
  finally
    LMediaRel.Free;
    LRowPt.Free;
    LMerges.Free;
    LCols.Free;
  end;
end;

// 쌓아 둔 콘텐츠 형식(새 그리기 부품·그림 확장자)을 [Content_Types].xml 에 더한다.
procedure TReportJob.AddContentTypes(AParts: TDictionary<string, TBytes>);
begin
  if FTypes.Count = 0 then
  begin
    Exit;
  end;

  var S := TEncoding.UTF8.GetString(CurrentPart(AParts, '[Content_Types].xml'));
  var LAdd := '';
  for var LType in FTypes do
  begin
    if LType.StartsWith('<Default ') then
    begin
      var LExt := AttrValue(LType, 'Extension');
      if Pos('extension="' + LowerCase(LExt) + '"', LowerCase(S)) > 0 then
      begin
        Continue;
      end;
    end;

    if Pos(LType, LAdd) = 0 then
    begin
      LAdd := LAdd + LType;
    end;
  end;

  Insert(LAdd, S, LastPos('</', S));
  AParts.AddOrSetValue('[content_types].xml', TEncoding.UTF8.GetBytes(S));
end;

procedure TReportJob.Run(const AOutputPath: string; const ARoot: IXLScope);
begin
  var LAnyBands := False;
  var LAnyContent := False;
  for var LSheet in FSheets do
  begin
    LAnyBands := LAnyBands or LSheet.HasBands;
    LAnyContent := LAnyContent or LSheet.HasContent;
  end;

  var LParts := TDictionary<string, TBytes>.Create;
  var LRemoved := TList<string>.Create;
  try
    if LAnyContent then
    begin
      FScopes.Clear;
      FScopes.Add(ARoot);
      for var LSheet in FSheets do
      begin
        if not LSheet.HasContent and not LAnyBands then
        begin
          Continue;
        end;

        FCur := LSheet;
        FNext := 1;
        LSheet.RootInst := TInst.Create;
        LSheet.Insts.Add(LSheet.RootInst);
        EmitBlock(LSheet.Root, LSheet.RootInst);
        LSheet.LastOut := FNext - 1;
      end;

      for var LSheet in FSheets do
      begin
        if LSheet.RootInst = nil then
        begin
          Continue;
        end;

        LParts.AddOrSetValue(NormPart(LSheet.Part), RewriteSheet(LSheet));
        if LAnyBands then
        begin
          CollectThreaded(LSheet);
          var LRels := FBook.ReadRels(LSheet.Part);
          try
            for var LRel in LRels.Values do
            begin
              var LData: TBytes;
              if not FBook.TryReadPart(LRel.Key, LData) then
              begin
                Continue;
              end;

              if LRel.Value.EndsWith('/drawing') then
              begin
                LParts.AddOrSetValue(NormPart(LRel.Key), RewriteDrawing(LSheet, LData));
              end
              else
              begin
                if LRel.Value.EndsWith('/table') then
                begin
                  LParts.AddOrSetValue(NormPart(LRel.Key), RewriteTable(LSheet, LData));
                end
                else
                begin
                  if LRel.Value.EndsWith('/comments') or LRel.Value.EndsWith('/threadedComment') then
                  begin
                    LParts.AddOrSetValue(NormPart(LRel.Key), RewriteComments(LSheet, LData));
                  end
                  else
                  begin
                    if LRel.Value.EndsWith('/vmlDrawing') then
                    begin
                      LParts.AddOrSetValue(NormPart(LRel.Key), RewriteVml(LSheet, LData));
                    end;
                  end;
                end;
              end;
            end;
          finally
            LRels.Free;
          end;
        end;

        if LSheet.Pics.Count > 0 then
        begin
          PlacePictures(LSheet, LParts);
        end;
      end;

      if LAnyBands then
      begin
        for var LName in FBook.PartNames do
        begin
          var LKey := NormPart(LName);
          if not LKey.EndsWith('.xml') then
          begin
            Continue;
          end;

          var LData: TBytes;
          if LKey.StartsWith('xl/charts/chart') then
          begin
            FBook.TryReadPart(LName, LData);
            LParts.AddOrSetValue(LKey, RewriteChart(LData));
          end
          else
          begin
            if LKey.StartsWith('xl/pivotcache/pivotcachedefinition') then
            begin
              FBook.TryReadPart(LName, LData);
              LParts.AddOrSetValue(LKey, RewritePivotCache(LData));
            end;
          end;
        end;
      end;

      // 값을 채운 셀과 수식의 캐시 값이 달라졌다: 계산 체인을 걷고 열 때 다시 계산하게 한다.
      var LData: TBytes;
      if FBook.TryReadPart(FBook.WorkbookPart, LData) then
      begin
        LParts.AddOrSetValue(NormPart(FBook.WorkbookPart), RewriteWorkbook(LData));
      end;

      if FCalcPart <> '' then
      begin
        LRemoved.Add(NormPart(FCalcPart));
        if FBook.TryReadPart('[Content_Types].xml', LData) then
        begin
          LParts.AddOrSetValue('[content_types].xml', RemoveElements(LData, 'Override', 'PartName',
            '/' + NormPart(FCalcPart)));
        end;

        var LSlash := LastDelimiter('/', FBook.WorkbookPart);
        var LWbRels := Copy(FBook.WorkbookPart, 1, LSlash) + '_rels/' + Copy(FBook.WorkbookPart, LSlash + 1, MaxInt) +
          '.rels';
        if FBook.TryReadPart(LWbRels, LData) then
        begin
          LParts.AddOrSetValue(NormPart(LWbRels), RemoveElements(LData, 'Relationship', 'Type', '/calcChain'));
        end;
      end;

      if (FXfs.Count > FXfBase) and FBook.TryReadPart(FStylesPart, LData) then
      begin
        LParts.AddOrSetValue(NormPart(FStylesPart), RewriteStyles(LData));
      end;

      AddContentTypes(LParts);
    end;

    WriteOutput(AOutputPath, LParts, LRemoved);
  finally
    LRemoved.Free;
    LParts.Free;
  end;
end;

procedure TReportJob.Scan(out AFields: TArray<string>; out ABands: TArray<TXLBandFields>);
begin
  var LFields := TList<string>.Create;
  var LBandNames := TList<string>.Create;
  var LBandFields := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  try
    var AddName :=
      procedure(AList: TList<string>; const AName: string)
      begin
        if (AName <> '_no') and (AName <> '.') and not AList.Contains(AName) then
        begin
          AList.Add(AName);
        end;
      end;

    for var LSheet in FSheets do
    begin
      var LStack := TList<string>.Create;
      try
        for var LRow in LSheet.Rows do
        begin
          if LRow.Marker > 0 then
          begin
            LStack.Add(LRow.MarkerName);
            if (LStack.Count = 1) and not LBandFields.ContainsKey(LRow.MarkerName) then
            begin
              LBandNames.Add(LRow.MarkerName);
              LBandFields.Add(LRow.MarkerName, TList<string>.Create);
            end;

            Continue;
          end;

          if LRow.Marker = -1 then
          begin
            if LStack.Count > 0 then
            begin
              LStack.Delete(LStack.Count - 1);
            end;

            Continue;
          end;

          for var LCell in LRow.Cells do
          begin
            if LCell.Kind <> ckText then
            begin
              Continue;
            end;

            for var LSeg in LCell.Segs do
            begin
              if not LSeg.IsField then
              begin
                Continue;
              end;

              if LStack.Count = 0 then
              begin
                AddName(LFields, LSeg.Text);
              end
              else
              begin
                if LStack.Count = 1 then
                begin
                  AddName(LBandFields[LStack[0]], LSeg.Text);
                end;
              end;
            end;
          end;
        end;
      finally
        LStack.Free;
      end;
    end;

    AFields := LFields.ToArray;
    SetLength(ABands, LBandNames.Count);
    for var I := 0 to LBandNames.Count - 1 do
    begin
      ABands[I] := TXLBandFields.Create(LBandNames[I], LBandFields[LBandNames[I]].ToArray);
    end;
  finally
    LBandFields.Free;
    LBandNames.Free;
    LFields.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TXLReportEngine'}

class procedure TXLReportEngine.Generate(const ATemplatePath, AOutputPath: string; const ARoot: IXLScope);
begin
  var LJob := TReportJob.Create(ATemplatePath);
  try
    LJob.Run(AOutputPath, ARoot);
  finally
    LJob.Free;
  end;
end;

class procedure TXLReportEngine.Scan(const ATemplatePath: string; out AFields: TArray<string>;
  out ABands: TArray<TXLBandFields>);
begin
  var LJob := TReportJob.Create(ATemplatePath);
  try
    LJob.Scan(AFields, ABands);
  finally
    LJob.Free;
  end;
end;

{$ENDREGION}

var
  EngineResStrings: array[0..4] of TResStringItem;

initialization
  EngineResStrings[0].Res := @SXLRTemplateOpen; EngineResStrings[0].Name := 'SXLRTemplateOpen';
  EngineResStrings[1].Res := @SXLRBandUnclosed; EngineResStrings[1].Name := 'SXLRBandUnclosed';
  EngineResStrings[2].Res := @SXLRBandMismatch; EngineResStrings[2].Name := 'SXLRBandMismatch';
  EngineResStrings[3].Res := @SXLRTooManyRows; EngineResStrings[3].Name := 'SXLRTooManyRows';
  EngineResStrings[4].Res := @SXLRSaveFailed; EngineResStrings[4].Name := 'SXLRSaveFailed';
  RegisterLangStrings('Data.Excel.XLReport.Engine', EngineResStrings);

finalization
  UnregisterLangStrings(EngineResStrings);

end.
