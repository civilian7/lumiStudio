{$WARN WIDECHAR_REDUCED OFF} // CharInSet is slow in loops
unit Vcl.TextEditor.Lines;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  System.Classes, System.Generics.Collections, System.SysUtils, Vcl.TextEditor.Consts, Vcl.TextEditor.Types, Vcl.TextEditor.Utils;

const
  TEXT_EDITOR_STRING_RECORD_SIZE = SizeOf(TTextEditorStringRecord);
  TEXT_EDITOR_MAX_STRING_COUNT = MaxInt div TEXT_EDITOR_STRING_RECORD_SIZE;

type
  TTextEditorLines = class;
  TTextEditorStringListSortCompare = function(const AList: TTextEditorLines; const ALeft, ARight: Integer): Integer;

  PEditorStringRecordItems = ^TTextEditorStringRecordItems;
  TTextEditorStringRecordItems = array [0 .. TEXT_EDITOR_MAX_STRING_COUNT - 1] of TTextEditorStringRecord;

  /// <summary>The line storage of the editor.</summary>
  /// <remarks>
  ///   It is a <c>TPersistent</c>, so it is stored in forms: the text is written to and read from the form file in the
  ///   same form as <c>TMemo.Lines</c> (<c>Lines.Strings = (...)</c>). Not written when empty.
  /// </remarks>
  TTextEditorLines = class(TPersistent)
  strict private
    FBufferSize: Integer;
    FCapacity: Integer;
    FCellWidthCounts: TDictionary<Integer, Integer>;
    FCellWidthOfWidestLine: Integer;
    FColumns: Boolean;
    FCount: Integer;
    FEncoding: System.SysUtils.TEncoding;
    FItems: PEditorStringRecordItems;
    FLengthCounts: TDictionary<Integer, Integer>;
    FLengthOfLongestLine: Integer;
    FLineBreak: TTextEditorLineBreak;
    FLoadingCancelled: Boolean;
    FMeasuresValid: Boolean;
    FOnAfterSetText: TNotifyEvent;
    FOnBeforePutted: TStringListChangeEvent;
    FOnBeforeSetText: TNotifyEvent;
    FOnChange: TNotifyEvent;
    FOnChanging: TNotifyEvent;
    FOnCleared: TNotifyEvent;
    FOnDeleted: TStringListChangeEvent;
    FOnInserted: TStringListChangeEvent;
    FOnPutted: TStringListChangeEvent;
    FOwner: TObject;
    FPaintProgress: TNotifyEvent;
    FProgressPosition: Byte;
    FProgressStep: Int64;
    FProgressType: TTextEditorProgressType;
    FSavingToStream: Boolean;
    FShowProgress: Boolean;
    FSortOptions: TTextEditorSortOptions;
    FStreaming: Boolean;
    FTabWidth: Integer;
    FTextLength: Integer;
    FTrailingLineBreak: Boolean;
    FTrimTrailingSpaces: Boolean;
    FUnknownCharHigh: Byte;
    FUnknownCharsVisible: Boolean;
    FUpdateCount: Integer;
    { the lines changed since TakeDirty: the first, and how many at the end are untouched (see NoteDirty) }
    FDirtyLow: Integer;
    FDirtyTail: Integer;
    class function CellWidthOf(const AExpanded: string): Integer; static;
    class function CountIn(const ACounts: TDictionary<Integer, Integer>; const AKey: Integer; const ADelta: Integer;
      var AMax: Integer): Boolean; static;
    function ExpandString(const AIndex: Integer): string;
    function GetCommaText: string;
    function GetEncoding(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding): System.SysUtils.TEncoding;
    function GetExpandedString(const AIndex: Integer): string;
    function GetExpandedStringLength(const AIndex: Integer): Integer;
    function GetFlags(const AIndex: Integer): TTextEditorStringFlags; inline;
    function GetLineBreakFromFlags(const AFlags: TTextEditorStringFlags): string; inline;
    function GetLineState(const AIndex: Integer): TTextEditorLineState;
    function GetPartialTextLength(const AStart, AEnd: Integer): Integer;
    function GetPartialTextStr(const AStart, AEnd: Integer): string;
    function GetRanges(const AIndex: Integer): TTextEditorLinesRange;
    function GetTextLines(const AIndex: Integer): string; inline;
    function IsValidIndex(const AIndex: Integer): Boolean; inline;
    procedure Grow;
    procedure InvalidateMeasures; inline;
    procedure LoadFirstRows(const AStream: TStream; const AStringList: TStringList; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding);
    procedure LoadLastRows(const AStream: TStream; const AStringList: TStringList; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding);
    procedure QuickSort(const ALeft, ARight: Integer; const ACompare: TTextEditorStringListSortCompare);
    procedure SetLineState(const AIndex: Integer; const AValue: TTextEditorLineState);
    procedure CountLine(const AExpanded: string; const ADelta: Integer);
    procedure NoteLineRemoved(const AIndex: Integer);
    procedure RecountMeasures;
    procedure SetColumns(const AValue: Boolean);
    procedure SetRanges(const AIndex: Integer; const ARange: TTextEditorLinesRange);
    procedure SetUnknownCharHigh;
    function HasStoredText: Boolean;
    procedure ReadStoredText(AReader: TReader);
    procedure WriteStoredText(AWriter: TWriter);
  protected
    procedure DefineProperties(AFiler: TFiler); override;
    function CompareStrings(const S1, S2: string): Integer;
    function GetCapacity: Integer;
    function GetCount: Integer;
    function GetStrings(const AIndex: Integer): string;
    function GetText: string;
    procedure InsertItem(const AIndex: Integer; const AValue: string);
    procedure SetBufferSize(const AValue: Integer);
    procedure TakeLineBreak;
    procedure SetCapacity(AValue: Integer);
    procedure SetCommaText(const AValue: string);
    procedure SetEncoding(const AValue: System.SysUtils.TEncoding);
    procedure SetStrings(const AIndex: Integer; const AValue: string);
    procedure SetTabWidth(const AValue: Integer);
    procedure SetText(const AValue: string);
    procedure SetUpdateState(AUpdating: Boolean);
  public
    constructor Create(AOwner: TObject);
    destructor Destroy; override;
    function Add(const AValue: string): Integer;
    function DefaultLineBreak: string;
    /// <summary>
    ///   Returns the length of the longest line as a character count with tabs expanded (a full-width
    ///   character is one character too).
    /// </summary>
    /// <remarks>
    ///   The number of lines per length is tracked, so one edit costs only the length of that line. All lines are
    ///   counted only on the first query after loading or changing the tab width. For the display width use
    ///   <see cref="GetCellWidthOfLongestLine"/>.
    /// </remarks>
    function GetLengthOfLongestLine: Integer;
    /// <summary>
    ///   Returns the width of the widest line as a number of display cells (a full-width character is 2
    ///   cells).
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="GetLengthOfLongestLine"/> is a character count. Hangul, Han characters and kana
    ///   take two cells in the monospace grid (the renderer draws them so: <c>FixedCellWidth</c>), so
    ///   measuring the pixel width by character count underestimates by up to half. The longest line and the
    ///   widest line can differ (a short Korean line against a long ASCII line), so it is counted separately.
    /// </remarks>
    function GetCellWidthOfLongestLine: Integer;
    function GetLineBreak(const AIndex: Integer): string;
    function GetTextLength: Integer;
    /// <summary>
    ///   Returns, from the start, up to <paramref name="ALimit"/> numbers of lines whose tab-expanded length is
    ///   <paramref name="AMinLength"/> or more.
    /// </summary>
    /// <param name="AMinLength">Lower bound of the expanded length (characters). Less than 1 is taken as 1: empty
    ///   lines are not returned.</param>
    /// <param name="ALimit">Upper limit of the number of lines returned.</param>
    /// <returns>Line numbers in ascending order. An empty array if none.</returns>
    /// <remarks>
    ///   Looks only at the expanded length in the line records: it does not build a string per line, so it is cheap
    ///   even when candidates are rare and it scans to the end.
    /// </remarks>
    function IndexesOfLinesAtLeast(const AMinLength: Integer; const ALimit: Integer): TArray<Integer>;
    function InternationalCharacterFound(var AChar, ALine: Integer): Boolean;
    function LineBreakLength(const AIndex: Integer): Integer;
    function StringLength(const AIndex: Integer): Integer;
    { see NoteDirty }
    procedure NoteDirty(const AFirst, ALast: Integer);
    procedure NoteAllDirty;
    function TakeDirty(out AFirst, ALast: Integer): Boolean;
    function Updating: Boolean;
    procedure AddLine(const AValue: string);
    procedure BeginUpdate;
    procedure Clear;
    procedure ClearCompareFlags;
    procedure CustomSort(const ABeginLine: Integer; const AEndLine: Integer; ACompare: TTextEditorStringListSortCompare); virtual;
    procedure Delete(const AIndex: Integer);
    procedure DeleteLines(const AIndex: Integer; const ACount: Integer);
    procedure DoTrimTrailingSpaces(const AIndex: Integer);
    procedure EndUpdate;
    procedure ExcludeFlag(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
    procedure IncludeFlag(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
    procedure Insert(AIndex: Integer; const AValue: string);
    procedure InsertLine(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
    procedure InsertLines(const AIndex, ACount: Integer; const AModified: Boolean; const AStrings: TStrings = nil);
    procedure InsertText(const AIndex: Integer; const AText: string);
    procedure LoadFromFile(const AFileName: string; const AEncoding: System.SysUtils.TEncoding);
    procedure LoadFromStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil);
    procedure LoadPartFromStream(const AStream: TStream; const AFrom: TTextEditorPartialLoadFrom; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding = nil);
    procedure LoadFromStrings(var AStrings: TStringList);
    procedure SaveToStream(AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil);
    procedure SetLineBreakFlags(const ALineBreak: TTextEditorLineBreak);
    procedure SetLineStates(const AIndexFrom: Integer; const AIndexTo: Integer; const ALineState: TTextEditorLineState);
    procedure Sort(const ABeginLine: Integer; const AEndLine: Integer); virtual;
    procedure SwapLines(const AIndex1, AIndex2: Integer);
    procedure Trim(const ATrimStyle: TTextEditorTrimStyle; const ABeginLine: Integer; const AEndLine: Integer);
    /// How many bytes of a stream or file are read at a time (512 KB; an editor gives its FileMaxReadBufferSize).
    /// Zero or less sets the default.
    property BufferSize: Integer read FBufferSize write SetBufferSize;
    property Columns: Boolean read FColumns write SetColumns;
    property CommaText: string read GetCommaText write SetCommaText;
    property Count: Integer read FCount;
    property Encoding: TEncoding read FEncoding write SetEncoding;
    property ExpandedStringLengths[const AIndex: Integer]: Integer read GetExpandedStringLength;
    property ExpandedStrings[const AIndex: Integer]: string read GetExpandedString;
    property Flags[const AIndex: Integer]: TTextEditorStringFlags read GetFlags;
    property Items: PEditorStringRecordItems read FItems;
    property LineBreak: TTextEditorLineBreak read FLineBreak write FLineBreak default lbCRLF;
    property LineState[const AIndex: Integer]: TTextEditorLineState read GetLineState write SetLineState;
    property LoadingCancelled: Boolean read FLoadingCancelled write FLoadingCancelled;
    property OnAfterSetText: TNotifyEvent read FOnAfterSetText write FOnAfterSetText;
    property OnBeforePutted: TStringListChangeEvent read FOnBeforePutted write FOnBeforePutted;
    property OnBeforeSetText: TNotifyEvent read FOnBeforeSetText write FOnBeforeSetText;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnChanging: TNotifyEvent read FOnChanging write FOnChanging;
    property OnCleared: TNotifyEvent read FOnCleared write FOnCleared;
    property OnDeleted: TStringListChangeEvent read FOnDeleted write FOnDeleted;
    property OnInserted: TStringListChangeEvent read FOnInserted write FOnInserted;
    property OnPutted: TStringListChangeEvent read FOnPutted write FOnPutted;
    property Owner: TObject read FOwner write FOwner;
    property PaintProgress: TNotifyEvent read FPaintProgress write FPaintProgress;
    property ProgressPosition: Byte read FProgressPosition write FProgressPosition;
    property ProgressStep: Int64 read FProgressStep write FProgressStep;
    property ProgressType: TTextEditorProgressType read FProgressType write FProgressType;
    property Ranges[const AIndex: Integer]: TTextEditorLinesRange read GetRanges write SetRanges;
    property ShowProgress: Boolean read FShowProgress write FShowProgress;
    property SortOptions: TTextEditorSortOptions read FSortOptions write FSortOptions;
    property Streaming: Boolean read FStreaming write FStreaming;
    property Strings[const AIndex: Integer]: string read GetStrings write SetStrings; default;
    property TabWidth: Integer read FTabWidth write SetTabWidth;
    property Text: string read GetText write SetText;
    property TextLines[const AIndex: Integer]: string read GetTextLines;
    property TrailingLineBreak: Boolean read FTrailingLineBreak write FTrailingLineBreak;
    property TrimTrailingSpaces: Boolean read FTrimTrailingSpaces write FTrimTrailingSpaces;
    property UnknownCharHigh: Byte read FUnknownCharHigh;
    property UnknownCharsVisible: Boolean write FUnknownCharsVisible;
  end;

  ETextEditorLinesException = class(Exception);

implementation

uses
  System.Character, System.Math, System.EncodingDetect, Vcl.TextEditor.Encoding, Vcl.TextEditor.Language;

const
  DefaultReadBufferSize = 524288;

{ TTextEditorLines }

function TTextEditorLines.HasStoredText: Boolean;
begin
  Result := (FCount > 1) or ((FCount = 1) and (GetStrings(0) <> ''));
end;

procedure TTextEditorLines.ReadStoredText(AReader: TReader);
begin
  NoteAllDirty;

  var LBuilder := TStringBuilder.Create;
  try
    AReader.ReadListBegin;
    var LFirst := True;
    while not AReader.EndOfList do
    begin
      if not LFirst then
      begin
        LBuilder.Append(sLineBreak);
      end;

      LFirst := False;
      LBuilder.Append(AReader.ReadString);
    end;
    AReader.ReadListEnd;
    SetText(LBuilder.ToString);
  finally
    LBuilder.Free;
  end;
end;

procedure TTextEditorLines.WriteStoredText(AWriter: TWriter);
begin
  AWriter.WriteListBegin;
  for var LIndex := 0 to FCount - 1 do
  begin
    AWriter.WriteString(GetStrings(LIndex));
  end;

  AWriter.WriteListEnd;
end;

procedure TTextEditorLines.DefineProperties(AFiler: TFiler);
begin
  inherited;
  AFiler.DefineProperty('Strings', ReadStoredText, WriteStoredText, HasStoredText);
end;

{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
procedure ListIndexOutOfBounds(const AIndex: Integer);
begin
  raise ETextEditorLinesException.CreateFmt(STextEditorListIndexOutOfBounds, [AIndex]);
end;
{$ENDIF}

constructor TTextEditorLines.Create;
begin
  inherited Create;

  FCount := 0;
  FBufferSize := DefaultReadBufferSize;
  FOwner := AOwner;
  FUpdateCount := 0;
  FLengthOfLongestLine := 0;
  FCellWidthCounts := TDictionary<Integer, Integer>.Create;
  FLengthCounts := TDictionary<Integer, Integer>.Create;
  FMeasuresValid := False;
  FSavingToStream := False;
  FShowProgress := False;
  FTextLength := 0;
  TabWidth := 4;
  FTrailingLineBreak := False;
  FLineBreak := lbCRLF;
  FEncoding := TEncoding.Default;
  Add(EmptyStr);
end;

procedure TTextEditorLines.SetBufferSize(const AValue: Integer);
begin
  if AValue > 0 then
    FBufferSize := AValue
  else
    FBufferSize := DefaultReadBufferSize;
end;

destructor TTextEditorLines.Destroy;
begin
  FOnChange := nil;
  FOnChanging := nil;

  if FCount > 0 then
    Finalize(FItems^[0], FCount);

  FCount := 0;
  SetCapacity(0);
  FreeAndNil(FCellWidthCounts);
  FreeAndNil(FLengthCounts);

  inherited;
end;

procedure TTextEditorLines.AddLine(const AValue: string);
begin
  Add(AValue + DefaultLineBreak);
end;

function TTextEditorLines.Add(const AValue: string): Integer;
begin
  Result := FCount;

  InsertItem(Result, AValue);

  if Assigned(OnInserted) then
    OnInserted(Self, Result, 1);
end;

function TTextEditorLines.CompareStrings(const S1, S2: string): Integer;
var
  LOptions: TCompareOptions;
begin
  if soRandom in FSortOptions then
    Exit(Random(2) - 1);

  LOptions := [];

  if soNatural in FSortOptions then
    Include(LOptions, coDigitAsNumbers);

  if soIgnoreCase in FSortOptions then
    Include(LOptions, coIgnoreCase);

  Result := string.Compare(S1, S2, LOptions);

  if soDesc in FSortOptions then
    Result := -1 * Result;
end;

function TTextEditorLines.GetLengthOfLongestLine: Integer;
begin
  { 주의: 값을 길이별 줄 수로 센다(2026-10-06). 예전에는 가장 긴 줄의 <b>번호</b>만 들고, 줄을 끼우거나 지울 때마다
    번호를 버려 다음 질의가 전 줄을 다시 훑었다 — 가변폭 글꼴의 가로 스크롤 범위가 캐럿마다 이것을 물어
    줄 나누기·줄 지우기마다 문서 길이만큼 들었다. 게다가 그 줄을 <b>줄이면</b> 번호가 그대로 남아
    줄어든 길이를 최대라고 답했다(더 긴 줄이 있어도). 셀 폭과 같은 자리에서 함께 센다. }
  if not FMeasuresValid then
  begin
    RecountMeasures;
  end;

  Result := FLengthOfLongestLine;
end;

class function TTextEditorLines.CellWidthOf(const AExpanded: string): Integer;
begin
  Result := 0;
  for var LIndex := 1 to AExpanded.Length do
  begin
    if IsWideChar(AExpanded[LIndex]) then
    begin
      Inc(Result, 2);
    end
    else
    begin
      Inc(Result);
    end;

  end;
end;

function TTextEditorLines.GetCellWidthOfLongestLine: Integer;
begin
  { 주의: 값을 캐시한다(2026-10-06). 예전에는 가지치기만 믿고 부를 때마다 전 줄을 훑었는데, 줄 길이가 고른
    문서에서는 가지치기가 거의 걸러내지 못한다 — 5만 줄에서 한 번에 약 8ms 였고, 이것을
    UpdateScrollBars → GetHorizontalScrollMax 가 <b>캐럿 위치를 정할 때마다</b> 불러 줄 바꿈을 끈 편집기의
    글자 하나 입력이 16ms, 줄 나누기가 33ms 였다(Test.TextEditor.LineScale 의 성능 측정·표본 추적).
    주의: 처음에는 「값 하나 + 유효 여부」만 두고 최대와 같은 폭의 줄이 빠지면 무효로 돌렸는데, 코드·표처럼
    <b>같은 폭 줄이 많은</b> 문서에서는 그 하나를 나누거나 줄일 때마다 전 줄을 다시 훑어 편집 한 번이 5~6ms
    였다(5만 줄). 하나뿐인 최대 줄을 줄이는 동안에도 매 글자 그랬다. 그래서 <b>폭별 줄 수</b>를 센다 —
    편집 한 번은 그 줄 길이에, 최대 줄이 사라질 때만 서로 다른 폭의 가짓수(보통 수백)에 비례한다.
    전 줄을 세는 것은 싣거나 탭 폭을 바꾼 뒤 처음 물을 때 한 번뿐이다. }
  if not FMeasuresValid then
  begin
    RecountMeasures;
  end;

  Result := FCellWidthOfWidestLine;
end;

procedure TTextEditorLines.RecountMeasures;
begin
  FCellWidthCounts.Clear;
  FLengthCounts.Clear;
  FCellWidthOfWidestLine := 0;
  FLengthOfLongestLine := 0;
  FMeasuresValid := True;

  for var LIndex := 0 to FCount - 1 do
  begin
    CountLine(ExpandedStrings[LIndex], 1);
  end;

end;

procedure TTextEditorLines.InvalidateMeasures;
begin
  FMeasuresValid := False;
end;

// 값 AKey 를 가진 줄 수를 ADelta 만큼 바꾸고 최대값 AMax 를 맞춘다. 수가 음수가 되면 False.
class function TTextEditorLines.CountIn(const ACounts: TDictionary<Integer, Integer>; const AKey: Integer;
  const ADelta: Integer; var AMax: Integer): Boolean;
begin
  var LCount: Integer;
  if not ACounts.TryGetValue(AKey, LCount) then
  begin
    LCount := 0;
  end;

  Inc(LCount, ADelta);

  if LCount < 0 then
  begin
    Exit(False);
  end;

  Result := True;

  if LCount = 0 then
  begin
    ACounts.Remove(AKey);
  end
  else
  begin
    ACounts.AddOrSetValue(AKey, LCount);
  end;

  if AKey > AMax then
  begin
    AMax := AKey;
  end
  else
  if (LCount = 0) and (AKey = AMax) then
  begin
    AMax := 0;
    for var LKey in ACounts.Keys do
    begin
      if LKey > AMax then
      begin
        AMax := LKey;
      end;

    end;
  end;

end;

// 펼친 글 AExpanded 인 줄 ADelta 개를 센 것에 더한다(빼려면 음수) — 셀 폭과 글자 수를 함께.
procedure TTextEditorLines.CountLine(const AExpanded: string; const ADelta: Integer);
begin
  if not FMeasuresValid then
  begin
    Exit;
  end;

  // 주의: 세지 않고 바뀐 줄이 있었다는 뜻이다 — 틀린 값을 들고 가느니 다음 질의에서 전부 다시 센다.
  if not CountIn(FCellWidthCounts, CellWidthOf(AExpanded), ADelta, FCellWidthOfWidestLine) or
    not CountIn(FLengthCounts, AExpanded.Length, ADelta, FLengthOfLongestLine) then
  begin
    InvalidateMeasures;
  end;

end;

// 빠지는(또는 바뀌기 직전의) 줄을 센 것에서 뺀다 — 지금의 탭 폭으로 펼친 글이어야 들어올 때 센 값과 같다.
procedure TTextEditorLines.NoteLineRemoved(const AIndex: Integer);
begin
  if FMeasuresValid then
  begin
    CountLine(ExpandedStrings[AIndex], -1);
  end;

end;

procedure TTextEditorLines.SetColumns(const AValue: Boolean);
begin
  if FColumns <> AValue then
  begin
    FColumns := AValue;
    InvalidateMeasures;

    // 탭을 펼치는 셈이 바뀐다 — 탭 폭을 바꿀 때(SetTabWidth)처럼 줄마다 펼친 길이를 다시 재게 한다.
    for var LIndex := 0 to FCount - 1 do
    begin
      FItems^[LIndex].ExpandedLength := -1;
      Exclude(FItems^[LIndex].Flags, sfHasNoTabs);
      Include(FItems^[LIndex].Flags, sfExpandedLengthUnknown);
    end;

  end;

end;

function TTextEditorLines.GetLineBreakFromFlags(const AFlags: TTextEditorStringFlags): string;
begin
  if (sfLineBreakCR in AFlags) and (sfLineBreakLF in AFlags) then
    Result := TControlCharacters.CarriageReturnLineFeed
  else
  if sfLineBreakLF in AFlags then
    Result := TControlCharacters.Linefeed
  else
  if sfLineBreakCR in AFlags then
    Result := TControlCharacters.CarriageReturn
  else
    Result := DefaultLineBreak;
end;

function TTextEditorLines.GetLineBreak(const AIndex: Integer): string;
var
  LFlags: TTextEditorStringFlags;
  LPStringRecord: PTextEditorStringRecord;
begin
  LFlags := [];
  LPStringRecord := @FItems^[AIndex];

  if Assigned(LPStringRecord) then
    LFlags := LPStringRecord^.Flags;

  Result := GetLineBreakFromFlags(LFlags);
end;

function TTextEditorLines.LineBreakLength(const AIndex: Integer): Integer;
var
  LLineBreak: string;
begin
  if (AIndex < 0) or (AIndex > FCount - 1) then
    Exit(0);

  if (AIndex = FCount - 1) and not FTrailingLineBreak then
    Result := 0
  else
  begin
    LLineBreak := GetLineBreak(AIndex);

    Result := LLineBreak.Length;
  end;
end;

function TTextEditorLines.StringLength(const AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex > FCount - 1) then
  begin
    Result := 0;
  end
  else
  begin
    Result := FItems^[AIndex].TextLine.Length;
  end;
end;

{ The lines AFirst..ALast (as they are numbered now) changed. Every routine that writes a line's text or moves lines
  says so here, so the editor tokenizes at the end of an update what the update touched - it did the whole text
  again, at every EndUpdate. Kept as the first changed line and the count of untouched lines at the end: lines put in
  or taken out between the two move neither. }
procedure TTextEditorLines.NoteDirty(const AFirst, ALast: Integer);
begin
  if AFirst < FDirtyLow then
    FDirtyLow := Max(AFirst, 0);

  var LTail := FCount - 1 - ALast;
  if LTail < FDirtyTail then
    FDirtyTail := Max(LTail, 0);
end;

procedure TTextEditorLines.NoteAllDirty;
begin
  FDirtyLow := 0;
  FDirtyTail := 0;
end;

function TTextEditorLines.TakeDirty(out AFirst, ALast: Integer): Boolean;
begin
  Result := (FDirtyLow < MaxInt) and (FCount > 0);
  if Result then
  begin
    AFirst := Min(FDirtyLow, FCount - 1);
    ALast := Max(FCount - 1 - FDirtyTail, AFirst);
  end;

  FDirtyLow := MaxInt;
  FDirtyTail := MaxInt;
end;

function TTextEditorLines.Updating: Boolean;
begin
  Result := FUpdateCount > 0;
end;

procedure TTextEditorLines.BeginUpdate;
begin
  if FUpdateCount = 0 then
    SetUpdateState(True);

  Inc(FUpdateCount);
end;

procedure TTextEditorLines.Clear;
begin
  NoteAllDirty;

  if FCount <> 0 then
  begin
    Finalize(FItems^[0], FCount);
    FCount := 0;
    SetCapacity(0);

    if Assigned(FOnCleared) then
      FOnCleared(Self);
  end;

  FLengthOfLongestLine := 0;
  InvalidateMeasures;
end;

procedure TTextEditorLines.Delete(const AIndex: Integer);
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex > FCount) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}

  NoteLineRemoved(AIndex);
  Finalize(FItems^[AIndex]);
  Dec(FCount);

  if AIndex < FCount then
    System.Move(FItems[AIndex + 1], FItems[AIndex], (FCount - AIndex) * TEXT_EDITOR_STRING_RECORD_SIZE);

  NoteDirty(AIndex - 1, AIndex);

  if Assigned(FOnDeleted) then
    FOnDeleted(Self, AIndex, 1);
end;

procedure TTextEditorLines.DeleteLines(const AIndex: Integer; const ACount: Integer);
var
  LCount: Integer;
  LLinesAfter: Integer;
begin
  LCount := ACount;

  if LCount > 0 then
  begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
    if (AIndex < 0) or (AIndex > FCount) then
      ListIndexOutOfBounds(AIndex);
{$ENDIF}

    LLinesAfter := FCount - (AIndex + LCount);

    if LLinesAfter < 0 then
      LCount := FCount - AIndex - 1;

    for var LIndex := AIndex to AIndex + LCount - 1 do
    begin
      if not FMeasuresValid then
      begin
        Break;
      end;

      NoteLineRemoved(LIndex);
    end;

    Finalize(FItems^[AIndex], LCount);

    if LLinesAfter > 0 then
      System.Move(FItems[AIndex + LCount], FItems[AIndex], LLinesAfter * TEXT_EDITOR_STRING_RECORD_SIZE);

    Dec(FCount, LCount);
    NoteDirty(AIndex - 1, AIndex);

    if Assigned(FOnDeleted) then
      FOnDeleted(Self, AIndex, LCount);
  end;
end;

function TTextEditorLines.ExpandString(const AIndex: Integer): string;
var
  LHasTabs: Boolean;
begin
  with FItems^[AIndex] do
  begin
    if TextLine.IsEmpty then
    begin
      Result := '';

      Exclude(Flags, sfExpandedLengthUnknown);
      Exclude(Flags, sfHasTabs);
      Include(Flags, sfHasNoTabs);

      ExpandedLength := 0;
    end
    else
    begin
      Result := ConvertTabs(TextLine, FTabWidth, LHasTabs, FColumns);

      Exclude(Flags, sfExpandedLengthUnknown);
      Exclude(Flags, sfHasTabs);
      Exclude(Flags, sfHasNoTabs);
      if LHasTabs then
      begin
        Include(Flags, sfHasTabs);
      end
      else
      begin
        Include(Flags, sfHasNoTabs);
      end;

      ExpandedLength := Result.Length;
    end;
  end;
end;

function NextChar(APChar: PChar): PChar;
begin
  Result := APChar;

  if (Result <> nil) and (Result^ <> #0) then
  begin
    Inc(Result);

    if Result^.IsLowSurrogate then
      Inc(Result);

    while Result^.GetUnicodeCategory = TUnicodeCategory.ucNonSpacingMark do
      Inc(Result);
  end;
end;

function TTextEditorLines.GetCommaText: string;
var
  LCount: Integer;
  LDelimiter: Char;
  LQuoteChar: Char;
  LDelimiters: set of Char;
  LUniDelimiters: Boolean;
  LStringBuilder: TStringBuilder;
  LText: string;
  LPChar: PChar;
begin
  LCount := GetCount;
  LDelimiter := ',';
  LQuoteChar := '"';

  if (LCount = 1) and (GetTextLines(0) = '') then
  begin
    if LQuoteChar = #0 then
    begin
      Result := '';
    end
    else
    begin
      Result := LQuoteChar + LQuoteChar;
    end;
  end
  else
  begin
    Result := '';

    LDelimiters := [];
    LUniDelimiters := False;

    if LQuoteChar <> #0 then
    begin
      LDelimiters := [Char(#0)];
      LUniDelimiters := (LQuoteChar >= #256) or (LDelimiter >= #256);

      if not LUniDelimiters then
        LDelimiters := LDelimiters + [Char(LQuoteChar), Char(LDelimiter)];

      LDelimiters := LDelimiters + [Char(#1)..Char(' ')];
    end;

    LStringBuilder := TStringBuilder.Create;
    try
      for var LIndex := 0 to LCount - 1 do
      begin
        LText := GetTextLines(LIndex);

        if LQuoteChar <> #0 then
        begin
          LPChar := PChar(LText);

          while not ((LPChar^ in LDelimiters) or LUniDelimiters and ((LPChar^ = LQuoteChar) or (LPChar^ = LDelimiter))) do
            LPChar := NextChar(LPChar);

          if (LPChar^ <> #0) then
            LText := AnsiQuotedStr(LText, LQuoteChar);
        end;

        LStringBuilder.Append(LText);
        LStringBuilder.Append(LDelimiter);
      end;

      if LStringBuilder.Length > 0 then
      begin
        LStringBuilder.Length := LStringBuilder.Length - 1;

        Result := LStringBuilder.ToString(True);
      end;
    finally
      LStringBuilder.Free;
    end;
  end;
end;

function TTextEditorLines.IsValidIndex(const AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FCount);
end;

function TTextEditorLines.GetStrings(const AIndex: Integer): string;
begin
  if IsValidIndex(AIndex) then
  begin
    Result := FItems^[AIndex].TextLine;
  end
  else
  begin
    Result := '';
  end;
end;

function TTextEditorLines.GetFlags(const AIndex: Integer): TTextEditorStringFlags;
begin
  Result := FItems^[AIndex].Flags;
end;

function TTextEditorLines.GetTextLines(const AIndex: Integer): string;
begin
  Result := FItems^[AIndex].TextLine;
end;

function TTextEditorLines.GetCapacity: Integer;
begin
  Result := FCapacity;
end;

function TTextEditorLines.GetCount: Integer;
begin
  Result := FCount;
end;

function TTextEditorLines.GetExpandedString(const AIndex: Integer): string;
begin
  if IsValidIndex(AIndex) then
  begin
    if sfHasNoTabs in FItems^[AIndex].Flags then
    begin
      Result := GetStrings(AIndex);
    end
    else
    begin
      Result := ExpandString(AIndex);
    end;
  end
  else
  begin
    Result := '';
  end;
end;

function TTextEditorLines.GetExpandedStringLength(const AIndex: Integer): Integer;
begin
  if IsValidIndex(AIndex) then
  begin
    if sfExpandedLengthUnknown in FItems^[AIndex].Flags then
    begin
      Result := ExpandedStrings[AIndex].Length;
    end
    else
    begin
      Result := FItems^[AIndex].ExpandedLength;
    end;
  end
  else
  begin
    Result := 0;
  end;
end;

function TTextEditorLines.GetLineState(const AIndex: Integer): TTextEditorLineState;
var
  LFlags: TTextEditorStringFlags;
begin
  Result := lsNone;

  if IsValidIndex(AIndex) then
  begin
    LFlags := FItems^[AIndex].Flags;

    if sfLineStateNormal in LFlags then
      Result := lsNormal
    else
    if sfLineStateModified in LFlags then
      Result := lsModified;
  end;
end;

procedure TTextEditorLines.ExcludeFlag(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
begin
  if IsValidIndex(AIndex) then
    Exclude(FItems^[AIndex].Flags, AFlag);
end;

procedure TTextEditorLines.IncludeFlag(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
begin
  if IsValidIndex(AIndex) then
    Include(FItems^[AIndex].Flags, AFlag);
end;

procedure TTextEditorLines.SetLineState(const AIndex: Integer; const AValue: TTextEditorLineState);
begin
  if IsValidIndex(AIndex) then
  with FItems^[AIndex] do
  if AValue = lsNormal then
  begin
    Exclude(Flags, sfLineStateModified);
    Include(Flags, sfLineStateNormal);
  end
  else
  if AValue = lsModified then
  begin
    Exclude(Flags, sfLineStateNormal);
    Include(Flags, sfLineStateModified);
  end;
end;

function TTextEditorLines.GetRanges(const AIndex: Integer): TTextEditorLinesRange;
begin
  if IsValidIndex(AIndex) then
  begin
    Result := FItems^[AIndex].Range;
  end
  else
  begin
    Result := nil;
  end;
end;

function TTextEditorLines.IndexesOfLinesAtLeast(const AMinLength: Integer; const ALimit: Integer): TArray<Integer>;
begin
  var LMinLength := AMinLength;
  if LMinLength < 1 then
  begin
    LMinLength := 1;
  end;

  var LFound := 0;
  SetLength(Result, 0);

  for var LIndex := 0 to FCount - 1 do
  begin
    if LFound >= ALimit then
    begin
      Break;
    end;

    var LPItem: PTextEditorStringRecord := @FItems^[LIndex];
    if sfExpandedLengthUnknown in LPItem^.Flags then
    begin
      ExpandString(LIndex);
    end;

    if LPItem^.ExpandedLength >= LMinLength then
    begin
      if LFound = Length(Result) then
      begin
        SetLength(Result, System.Math.Max(16, LFound * 2));
      end;

      Result[LFound] := LIndex;
      Inc(LFound);
    end;

  end;

  SetLength(Result, LFound);
end;

function TTextEditorLines.GetTextLength: Integer;
begin
  Result := 0;

  for var LIndex := 0 to FCount - 1 do
  with FItems^[LIndex] do
  begin
    if FSavingToStream and TrimTrailingSpaces then
    begin
      NoteAllDirty;
      TextLine := Vcl.TextEditor.Utils.TrimRight(TextLine);
      // 주의: 펼친 길이를 다시 재게 한다 — 남겨 두면 ExpandedStringLengths 가 다듬기 전 길이를 읽는다.
      Include(Flags, sfExpandedLengthUnknown);
    end;

    if FSavingToStream and (sfEmptyLine in Flags) then
      Continue;

    Inc(Result, TextLine.Length + LineBreakLength(LIndex));
  end;
end;

function TTextEditorLines.InternationalCharacterFound(var AChar, ALine: Integer): Boolean;
var
  LLength: Integer;
  LPValue, LPLastChar, LPStart: PChar;
  LStringRecord: TTextEditorStringRecord;
begin
  Result := True;

  for var LIndex := 0 to FCount - 1 do
  begin
    LStringRecord := FItems^[LIndex];

    LLength := LStringRecord.TextLine.Length;

    if LLength > 0 then
    begin
      LPValue := @LStringRecord.TextLine[1];
      LPStart := LPValue;
      LPLastChar := @LStringRecord.TextLine[LLength];

      while LPValue <= LPLastChar do
      begin
        if Ord(LPValue^) > TCharacters.AnsiCharHigh then
        begin
          ALine := LIndex;
          AChar := LPValue - LPStart + 1;

          Exit;
        end;

        Inc(LPValue);
      end;
    end;
  end;

  Result := False;
end;

function TTextEditorLines.GetPartialTextLength(const AStart, AEnd: Integer): Integer;
begin
  Result := 0;

  for var LIndex := AStart to AEnd - 1 do
  with FItems^[LIndex] do
  begin
    if FSavingToStream and TrimTrailingSpaces then
    begin
      NoteAllDirty;
      TextLine := Vcl.TextEditor.Utils.TrimRight(TextLine);
      // 주의: 펼친 길이를 다시 재게 한다 — 남겨 두면 ExpandedStringLengths 가 다듬기 전 길이를 읽는다.
      Include(Flags, sfExpandedLengthUnknown);
    end;

    if FSavingToStream and (sfEmptyLine in Flags) then
      Continue;

    Inc(Result, TextLine.Length + LineBreakLength(LIndex));
  end;
end;

procedure TTextEditorLines.ClearCompareFlags;
begin
  NoteAllDirty;

  for var LIndex := 0 to FCount - 1 do
    Exclude(FItems^[LIndex].Flags, sfModify);

  for var LIndex := Count - 1 downto 0 do
  if sfEmptyLine in FItems^[LIndex].Flags then
  begin
    NoteLineRemoved(LIndex);
    Finalize(FItems^[LIndex]);
    Dec(FCount);

    if LIndex < FCount then
      System.Move(FItems[LIndex + 1], FItems[LIndex], (FCount - LIndex) * TEXT_EDITOR_STRING_RECORD_SIZE);
  end;
end;

function TTextEditorLines.DefaultLineBreak: string;
begin
  case FLineBreak of
    lbCRLF:
      Result := TControlCharacters.CarriageReturnLinefeed;
    lbCR:
      Result := TControlCharacters.CarriageReturn;
    lbLF:
      Result := TControlCharacters.Linefeed;
  end;
end;

function TTextEditorLines.GetPartialTextStr(const AStart, AEnd: Integer): string;
var
  LSize: Integer;
  LPValue: PChar;
  LIndex2, LLength, LLineBreakLength: Integer;
  LLineBreak: string;
  LStringRecord: TTextEditorStringRecord;
begin
  if FTextLength = 0 then
  begin
    LSize := GetPartialTextLength(AStart, AEnd);
  end
  else
  begin
    LSize := FTextLength;
  end;

  SetString(Result, nil, LSize);

  FTextLength := 0;

  LPValue := Pointer(Result);

  for var LIndex := AStart to AEnd - 1 do
  begin
    LStringRecord := FItems^[LIndex];

    if FSavingToStream and (sfEmptyLine in LStringRecord.Flags) then
      Continue;

    LLineBreak := GetLineBreakFromFlags(LStringRecord.Flags);
    LLineBreakLength := LLineBreak.Length;
    LLength := LStringRecord.TextLine.Length;

    if LLength <> 0 then
    begin
      System.Move(Pointer(LStringRecord.TextLine)^, LPValue^, LLength * SizeOf(Char));

      LIndex2 := 0;

      while LIndex2 < LLength do
      begin
        if LPValue^ = TControlCharacters.Substitute then
          LPValue^ := TControlCharacters.Null;

        Inc(LPValue);
        Inc(LIndex2);
      end;
    end;

    if FTrailingLineBreak or (LIndex < Count - 1) then
    begin
      System.Move(Pointer(LLineBreak)^, LPValue^, LLineBreakLength * SizeOf(Char));
      Inc(LPValue, LLineBreakLength);
    end;
  end;
end;

function TTextEditorLines.GetText: string;
var
  LSize: Integer;
  LStringRecord: TTextEditorStringRecord;
  LPValue: PChar;
  LIndex2, LLength, LLineBreakLength: Integer;
  LLineBreak: string;
begin
  if FTextLength = 0 then
  begin
    LSize := GetTextLength;
  end
  else
  begin
    LSize := FTextLength;
  end;

  FTextLength := 0;

  SetString(Result, nil, LSize);

  LPValue := Pointer(Result);

  for var LIndex := 0 to FCount - 1 do
  begin
    LStringRecord := FItems^[LIndex];

    if FSavingToStream and (sfEmptyLine in LStringRecord.Flags) then
      Continue;

    LLineBreak := GetLineBreakFromFlags(LStringRecord.Flags);
    LLineBreakLength := LLineBreak.Length;
    LLength := LStringRecord.TextLine.Length;

    if LLength <> 0 then
    begin
      System.Move(Pointer(LStringRecord.TextLine)^, LPValue^, LLength * SizeOf(Char));
      LIndex2 := 0;

      while LIndex2 < LLength do
      begin
        if LPValue^ = TControlCharacters.Substitute then
          LPValue^ := TControlCharacters.Null;

        Inc(LPValue);
        Inc(LIndex2);
      end;
    end;

    if FTrailingLineBreak or (LIndex < Count - 1) then
    begin
      System.Move(Pointer(LLineBreak)^, LPValue^, LLineBreakLength * SizeOf(Char));
      Inc(LPValue, LLineBreakLength);
    end;
  end;
end;

procedure TTextEditorLines.Grow;
begin
  SetCapacity(GrowCollection(FCapacity, FCount + 1));
end;

procedure TTextEditorLines.Insert(AIndex: Integer; const AValue: string);
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex > FCount) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}
  BeginUpdate;

  InsertItem(AIndex, AValue);

  EndUpdate;

  if Assigned(FOnInserted) then
    FOnInserted(Self, AIndex, 1);
end;

procedure TTextEditorLines.InsertItem(const AIndex: Integer; const AValue: string);
begin
  if FCount = FCapacity then
    Grow;

  if AIndex < FCount then
    System.Move(FItems^[AIndex], FItems^[AIndex + 1], (FCount - AIndex) * TEXT_EDITOR_STRING_RECORD_SIZE);

  with FItems^[AIndex] do
  begin
    Pointer(TextLine) := nil;
    TextLine := AValue;
    Range := nil;
    ExpandedLength := -1;
    Flags := [sfExpandedLengthUnknown];
  end;

  Inc(FCount);
  NoteDirty(AIndex, AIndex);

  if FMeasuresValid then
  begin
    var LHasTabs: Boolean;
    CountLine(ConvertTabs(AValue, FTabWidth, LHasTabs, FColumns), 1);
  end;

end;

procedure TTextEditorLines.InsertLine(const AIndex: Integer; const AFlag: TTextEditorStringFlag);
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex > FCount) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}
  SetCapacity(FCount + 1);

  if AIndex < FCount then
    System.Move(FItems^[AIndex], FItems^[AIndex + 1], (FCount - AIndex) * TEXT_EDITOR_STRING_RECORD_SIZE);

  with FItems^[AIndex] do
  begin
    Pointer(TextLine) := nil;
    TextLine := '';
    Range := nil;
    // 빈 줄이니 펼친 길이는 0 이다 — -1 로 두면 ExpandedStringLengths 가 -1 을 돌려준다.
    ExpandedLength := 0;
    Flags := [AFlag];
  end;

  Inc(FCount);
  NoteDirty(AIndex, AIndex);
  CountLine('', 1);

  if Assigned(OnInserted) and (AFlag <> sfEmptyLine) then
    OnInserted(Self, AIndex, 1);
end;

procedure TTextEditorLines.InsertLines(const AIndex, ACount: Integer; const AModified: Boolean; const AStrings: TStrings = nil);
var
  LIndex: Integer;
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex > FCount) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}
  if ACount > 0 then
  begin
    SetCapacity(FCount + ACount);

    if AIndex < FCount then
      System.Move(FItems^[AIndex], FItems^[AIndex + ACount], (FCount - AIndex) * TEXT_EDITOR_STRING_RECORD_SIZE);

    if FMeasuresValid and Assigned(AStrings) then
    begin
      for var LString := 0 to ACount - 1 do
      begin
        var LHasTabs: Boolean;
        CountLine(ConvertTabs(AStrings[LString], FTabWidth, LHasTabs, FColumns), 1);
      end;

    end
    else
    begin
      CountLine('', ACount);
    end;

    LIndex := 0;

    for var LLine := AIndex to AIndex + ACount - 1 do
    with FItems^[LLine] do
    begin
      Pointer(TextLine) := nil;

      if Assigned(AStrings) then
        TextLine := AStrings[LIndex];

      Inc(LIndex);
      Range := nil;
      ExpandedLength := -1;
      if AModified then
      begin
        Flags := [sfExpandedLengthUnknown, sfLineStateModified];
      end
      else
      begin
        Flags := [sfExpandedLengthUnknown];
      end;
    end;

    Inc(FCount, ACount);
    NoteDirty(AIndex, AIndex + ACount - 1);

    if Assigned(OnInserted) then
      OnInserted(Self, AIndex, ACount);
  end;
end;

procedure TTextEditorLines.InsertText(const AIndex: Integer; const AText: string);
var
  LStringList: TStringList;
begin
  if AText.IsEmpty then
    Exit;

  LStringList := TStringList.Create;
  try
    LStringList.Text := AText;
    InsertLines(AIndex, LStringList.Count, True, LStringList);
  finally
    LStringList.Free;
  end;
end;

procedure TTextEditorLines.SetUnknownCharHigh;
begin
  FUnknownCharHigh := 0;

  if FUnknownCharsVisible then
  begin
    if Encoding = System.SysUtils.TEncoding.ANSI then
      FUnknownCharHigh := TCharacters.ANSICharHigh
    else
    if Encoding = System.SysUtils.TEncoding.ASCII then
      FUnknownCharHigh := TCharacters.ASCIICharHigh;
  end;
end;

function StringListCompareStrings(const AList: TTextEditorLines; const ALeft, ARight: Integer): Integer;
begin
  Result := AList.CompareStrings(AList[ALeft], AList[ARight]);
end;

{ new lines end as the text's first one does; a text of one line says nothing }
procedure TTextEditorLines.TakeLineBreak;
begin
  if FCount = 0 then
    Exit;

  var LFlags := FItems^[0].Flags * [sfLineBreakCR, sfLineBreakLF];

  if LFlags = [sfLineBreakCR, sfLineBreakLF] then
    FLineBreak := lbCRLF
  else
  if LFlags = [sfLineBreakCR] then
    FLineBreak := lbCR
  else
  if LFlags = [sfLineBreakLF] then
    FLineBreak := lbLF;
end;

procedure TTextEditorLines.SetLineBreakFlags(const ALineBreak: TTextEditorLineBreak);
begin
  for var LLine := 0 to Count - 1 do
  with Items^[LLine] do
  case ALineBreak of
    lbCRLF:
      begin
        Include(Flags, sfLineBreakCR);
        Include(Flags, sfLineBreakLF);
      end;
    lbCR:
      begin
        Include(Flags, sfLineBreakCR);
        Exclude(Flags, sfLineBreakLF);
      end;
    lbLF:
      begin
        Exclude(Flags, sfLineBreakCR);
        Include(Flags, sfLineBreakLF);
      end;
  end;
end;

procedure TTextEditorLines.SetLineStates(const AIndexFrom: Integer; const AIndexTo: Integer; const ALineState: TTextEditorLineState);
begin
  for var LIndex := AIndexFrom to AIndexTo do
  with FItems^[LIndex] do
  case ALineState of
    lsNormal:
      if sfLineStateModified in Flags then
      begin
        Exclude(Flags, sfLineStateModified);
        Include(Flags, sfLineStateNormal);
      end;
    lsModified:
      begin
        Exclude(Flags, sfLineStateNormal);
        Include(Flags, sfLineStateModified);
      end;
  end;
end;

procedure TTextEditorLines.Sort(const ABeginLine: Integer; const AEndLine: Integer);
begin
  CustomSort(ABeginLine, AEndLine, StringListCompareStrings);
end;

procedure TTextEditorLines.Trim(const ATrimStyle: TTextEditorTrimStyle; const ABeginLine: Integer; const AEndLine: Integer);
begin
  InvalidateMeasures;
  NoteDirty(ABeginLine, AEndLine);

  for var LIndex := ABeginLine to AEndLine do
  with FItems^[LIndex] do
  begin
    case ATrimStyle of
      tsBoth:
        TextLine := Vcl.TextEditor.Utils.Trim(TextLine);
      tsLeft:
        TextLine := Vcl.TextEditor.Utils.TrimLeft(TextLine);
      tsRight:
        TextLine := Vcl.TextEditor.Utils.TrimRight(TextLine);
    end;

    // 주의: 펼친 길이를 다시 재게 한다 — 남겨 두면 ExpandedStringLengths 가 다듬기 전 길이를 읽는다.
    Include(Flags, sfExpandedLengthUnknown);
  end;
end;

procedure TTextEditorLines.CustomSort(const ABeginLine: Integer; const AEndLine: Integer;
  ACompare: TTextEditorStringListSortCompare);
begin
  if FCount > 1 then
    QuickSort(ABeginLine, AEndLine, ACompare);
end;

procedure TTextEditorLines.SwapLines(const AIndex1, AIndex2: Integer);
var
  LItem1: PTextEditorStringRecord;
  LItem2: PTextEditorStringRecord;
  LTemp: TTextEditorStringRecord;
begin
  NoteDirty(Min(AIndex1, AIndex2), Max(AIndex1, AIndex2));

  LItem1 := @FItems[AIndex1];
  LItem2 := @FItems[AIndex2];
  LTemp := LItem1^;

  LItem1^ := LItem2^;
  LItem2^ := LTemp;
end;

procedure TTextEditorLines.QuickSort(const ALeft, ARight: Integer; const ACompare: TTextEditorStringListSortCompare);
var
  LLeft, LRight, LMiddle: Integer;
begin
  LLeft := ALeft;
  LRight := ARight;
  LMiddle := (ALeft + ARight) shr 1;

  repeat
    while ACompare(Self, LLeft, LMiddle) < 0 do
      Inc(LLeft);

    while ACompare(Self, LRight, LMiddle) > 0 do
      Dec(LRight);

    if LLeft <= LRight then
    begin
      if LLeft <> LRight then
        SwapLines(LLeft, LRight);

      if LMiddle = LLeft then
        LMiddle := LRight
      else
      if LMiddle = LRight then
        LMiddle := LLeft;

      Inc(LLeft);
      Dec(LRight);
    end;
  until LLeft > LRight;

  if LRight > ALeft then
    QuickSort(ALeft, LRight, ACompare);

  if LLeft < ARight then
    QuickSort(LLeft, ARight, ACompare);
end;

procedure TTextEditorLines.LoadFromStrings(var AStrings: TStringList);
begin
  NoteAllDirty;

  FStreaming := True;

  BeginUpdate;
  try
    if Assigned(FOnBeforeSetText) then
      FOnBeforeSetText(Self);

    Clear;
    InvalidateMeasures;
    FCount := AStrings.Count;

    if FCount > 0 then
    begin
      SetCapacity(AStrings.Capacity);

      for var LIndex := 0 to FCount - 1 do
      with FItems^[LIndex] do
      begin
        Pointer(TextLine) := nil;
        TextLine := AStrings[LIndex];
        Range := nil;
        ExpandedLength := -1;
        Flags := [sfExpandedLengthUnknown];
        OriginalLineNumber := LIndex;
      end;
    end;
  finally
    EndUpdate;
  end;

  if Assigned(FOnInserted) then
    FOnInserted(Self, 0, FCount);

  if Assigned(FOnChange) then
    FOnChange(Self);

  if Assigned(FOnAfterSetText) then
    FOnAfterSetText(Self);

  FStreaming := False;
end;

procedure TTextEditorLines.LoadFromFile(const AFileName: string; const AEncoding: System.SysUtils.TEncoding);
var
  LFileStream: TFileStream;
begin
  if not FileExists(AFilename) then
    Exit;

  LFileStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LFileStream, AEncoding);
  finally
    LFileStream.Free;
  end;
end;

function TTextEditorLines.GetEncoding(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding): System.SysUtils.TEncoding;
var
  LBufferSize: Int64;
  LBuffer: TBytes;
  LBomEncoding: System.SysUtils.TEncoding;
begin
  Result := nil;

  if Assigned(AEncoding) then
    Result := AEncoding
  else
  begin
    if AStream.Size > FBufferSize then
    begin
      LBufferSize := FBufferSize;
    end
    else
    begin
      LBufferSize := AStream.Size;
    end;

    SetLength(LBuffer, LBufferSize);

    AStream.ReadBuffer(LBuffer, Length(LBuffer));
    try
      { 인코딩 판정은 System.EncodingDetect 단일 구현을 쓴다 — 예전엔 TextEditor 자체 휴리스틱과
        System.Utils/System.EncodingDetect 이 각각 달라 같은 파일을 다르게 판정할 수 있었다.
        스트림 앞부분만 읽으므로 절단 허용(True) 이 필수 — 그렇지 않으면 버퍼 경계가
        한글 3바이트 문자를 가를 때 UTF-8 파일이 ANSI 로 오판된다. }
      if TEncodingDetector.HasBom(LBuffer, LBomEncoding) then
        Result := LBomEncoding
      else
      if TEncodingDetector.IsValidUtf8(LBuffer, True) then
        Result := Vcl.TextEditor.Encoding.TEncoding.UTF8WithoutBOM
      else
        System.SysUtils.TEncoding.GetBufferEncoding(LBuffer, Result);
    finally
      SetLength(LBuffer, 0);
    end;
  end;
end;

procedure TTextEditorLines.LoadFromStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil);
var
  LBufferSize: Int64;
  LProgress: Int64;
  LProgressPosition: Int64;
  LLineBreak: Boolean;
  LStreamReader: TStreamReader;
  LPValue, LPLastChar, LPStartValue: PChar;
  LContent: string;
  LReadCount: Integer;
  LTempLine: string;
  LCharBuffer: TCharArray;
  LFlags: TTextEditorStringFlags;
begin
  NoteAllDirty;

  FStreaming := True;
  FLoadingCancelled := False;

  Encoding := GetEncoding(AStream, AEncoding);

  LProgress := FProgressStep;
  LProgressPosition := 0;
  LLineBreak := True;

  BeginUpdate;
  try
    Clear;

    AStream.Position := 0;
    if AStream.Size > FBufferSize then
    begin
      LBufferSize := FBufferSize;
    end
    else
    begin
      LBufferSize := AStream.Size;
    end;

    LStreamReader := TStreamReader.Create(AStream, Encoding, True, LBufferSize);
    try
      try
        SetLength(LCharBuffer, LBufferSize);

        while not LStreamReader.EndOfStream and not FLoadingCancelled do
        begin
          LReadCount := LStreamReader.ReadBlock(LCharBuffer, 0, LBufferSize);

          if LReadCount > 0 then
          begin
            SetString(LContent, PChar(@LCharBuffer[0]), LReadCount);

            LPValue := @LContent[1];
            LPLastChar := @LContent[LReadCount];

            while LPValue <= LPLastChar do
            begin
              LPStartValue := LPValue;

              while LPValue <= LPLastChar do
              begin
                if IsLineTerminatorCharacter(LPValue^) then
                  Break;

                if LPValue^ = TControlCharacters.Null then
                  LPValue^ := TControlCharacters.Substitute;

                Inc(LPValue);
              end;

              if FCount = FCapacity then
                Grow;

              with FItems^[FCount] do
              begin
                if LLineBreak then
                  Pointer(TextLine) := nil;

                if LPValue = LPStartValue then
                  TextLine := ''
                else
                  SetString(TextLine, LPStartValue, LPValue - LPStartValue);

                if not LLineBreak then
                  TextLine := LTempLine + TextLine;

                Range := nil;
                ExpandedLength := -1;
                Flags := [sfExpandedLengthUnknown];
                OriginalLineNumber := FCount;

                if LPValue^ = TControlCharacters.CarriageReturn then
                begin
                  Inc(LPValue);
                  Include(Flags, sfLineBreakCR);
                end;

                if LPValue^ = TControlCharacters.Linefeed then
                begin
                  Inc(LPValue);
                  Include(Flags, sfLineBreakLF);
                end;

                LLineBreak := Flags * [sfLineBreakCR, sfLineBreakLF] <> [];

                if LLineBreak then
                  Inc(FCount)
                else
                  LTempLine := TextLine;
              end;

              if FShowProgress then
              begin
                Inc(LProgressPosition, LPValue - LPStartValue);

                if LProgressPosition > LProgress then
                begin
                  Inc(FProgressPosition);

                  if Assigned(FPaintProgress) then
                    FPaintProgress(nil);

                  Inc(LProgress, FProgressStep);
                end;
              end;
            end;
          end;
        end;

        if not LLineBreak then
          Inc(FCount);

        if FCount > 0 then
        begin
          if LLineBreak then
          begin
            if FCount = FCapacity then
              Grow;

            with FItems^[FCount] do
            begin
              Pointer(TextLine) := nil;
              TextLine := '';
              Range := nil;
              ExpandedLength := -1;
              Flags := [sfExpandedLengthUnknown];
              OriginalLineNumber := FCount;
            end;

            Inc(FCount);
          end;

          TakeLineBreak;
        end;
      except
        on E: Exception do
          raise ETextEditorLinesException.Create(E.Message);
      end;
    finally
      LStreamReader.Free;
    end;
  finally
    // 읽는 동안 진행 표시가 그리면 반쯤 읽은 줄로 폭을 캐시할 수 있고, 그 뒤 줄 이어 붙이기는 캐시를 거치지 않는다.
    InvalidateMeasures;
    EndUpdate;
  end;

  FStreaming := False;
end;

procedure TTextEditorLines.LoadFirstRows(const AStream: TStream; const AStringList: TStringList; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding);
var
  LSavedPosition: Int64;
  LReader: TStreamReader;
  LCount: Integer;
  LLine: string;
begin
  NoteAllDirty;

  AStringList.Clear;

  if AStream.Size = 0 then
    Exit;

  LSavedPosition := AStream.Position;
  try
    AStream.Position := 0;

    LReader := TStreamReader.Create(AStream, AEncoding);
    try
      LCount := 0;

      while not LReader.EndOfStream and (LCount < ARows) do
      begin
        LLine := LReader.ReadLine;

        AStringList.Add(LLine);

        Inc(LCount);
      end;
    finally
      LReader.Free;
    end;
  finally
    AStream.Position := LSavedPosition;
  end;
end;

procedure TTextEditorLines.LoadLastRows(const AStream: TStream; const AStringList: TStringList; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding);
const
  CHUNK_SIZE = 4096;
var
  LSavedPosition: Int64;
  LBuffer: TBytes;
  LFilePos: Int64;
  LBytesRead: Integer;
  LinesFound: Integer;
  LStartPos: Int64;
  LChunkSize: Integer;
  LReader: TStreamReader;
begin
  NoteAllDirty;

  AStringList.Clear;

  if AStream.Size = 0 then
    Exit;

  LSavedPosition := AStream.Position;
  try
    LFilePos := AStream.Size;
    LinesFound := 0;
    LStartPos := 0;
    SetLength(LBuffer, CHUNK_SIZE);

    if LFilePos > 0 then
      Dec(LFilePos);

    while (LFilePos > 0) and (LinesFound < ARows) do
    begin
      LChunkSize := Min(CHUNK_SIZE, LFilePos);
      LFilePos := LFilePos - LChunkSize;
      AStream.Position := LFilePos;
      LBytesRead := AStream.Read(LBuffer[0], LChunkSize);

      for var LIndex := LBytesRead - 1 downto 0 do
      if LBuffer[LIndex] = 10 then
      begin
        Inc(LinesFound);

        if LinesFound = ARows then
        begin
          LStartPos := LFilePos + LIndex + 1;
          Break;
        end;
      end;
    end;

    AStream.Position := LStartPos;

    LReader := TStreamReader.Create(AStream, AEncoding, False);
    try
      while not LReader.EndOfStream do
        AStringList.Add(LReader.ReadLine);
    finally
      LReader.Free;
    end;
  finally
    AStream.Position := LSavedPosition;
  end;
end;

procedure TTextEditorLines.LoadPartFromStream(const AStream: TStream; const AFrom: TTextEditorPartialLoadFrom; const ARows: Integer; const AEncoding: System.SysUtils.TEncoding = nil);
var
  LStringList: TStringList;
  LStringStream: TStringStream;
begin
  NoteAllDirty;

  Encoding := GetEncoding(AStream, AEncoding);

  LStringList := TStringList.Create;
  try
    case AFrom of
      plfHead: LoadFirstRows(AStream, LStringList, ARows, Encoding);
      plfTail: LoadLastRows(AStream, LStringList, ARows, Encoding);
    end;

    LStringStream := TStringStream.Create;
    try
      LStringList.SaveToStream(LStringStream);

      LoadFromStream(LStringStream, Encoding);
    finally
      LStringStream.Free;
    end;
  finally
    LStringList.Free;
  end;
end;

procedure TTextEditorLines.SaveToStream(AStream: TStream; const AEncoding: System.SysUtils.TEncoding);
var
  LBuffer: TBytes;
  LPreamble: TArray<Byte>;
  LText: string;
  LStart, LPreviousStart, LEnd, LLineInc: Integer;
begin
  if Assigned(AEncoding) then
    FEncoding := AEncoding;

  FStreaming := True;
  FSavingToStream := True;
  try
    LPreamble := FEncoding.GetPreamble;

    if Length(LPreamble) > 0 then
      AStream.WriteBuffer(LPreamble[0], Length(LPreamble));

    FTextLength := GetTextLength;

    if FTextLength >= TMaxValues.TextLength then
    begin
      LPreviousStart := 0;
      LEnd := 0;
      LLineInc := FCount shr 1;

      while LEnd < FCount do
      begin
        LStart := LEnd;
        LEnd := Min(LEnd + LLineInc, FCount);
        FTextLength := GetPartialTextLength(LStart, LEnd);

        if FTextLength >= TMaxValues.TextLength then
        begin
          LEnd := LPreviousStart;
          LLineInc := LLineInc shr 1;
        end
        else
        begin
          LPreviousStart := LStart;
          LText := GetPartialTextStr(LStart, LEnd);
          LBuffer := FEncoding.GetBytes(LText);
          SetLength(LText, 0);
          AStream.WriteBuffer(LBuffer[0], Length(LBuffer));
        end;
      end
    end
    else
    if FTextLength > 0 then
    begin
      LText := GetText;
      LBuffer := FEncoding.GetBytes(LText);
      SetLength(LText, 0);
      AStream.WriteBuffer(LBuffer[0], Length(LBuffer));
    end;
  finally
    // 끝 공백 자르기가 줄을 직접 줄였을 수 있다.
    if TrimTrailingSpaces then
    begin
      InvalidateMeasures;
    end;

    FSavingToStream := False;
    FStreaming := False;
  end;
end;

procedure TTextEditorLines.SetStrings(const AIndex: Integer; const AValue: string);
var
  LHasTabs: Boolean;
begin
  if (AIndex = 0) and (FCount = 0) or (FCount = AIndex) then
  begin
    Add(AValue);
    Include(FItems^[AIndex].Flags, sfLineStateModified);
  end
  else
  begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
    if (AIndex < 0) or (AIndex >= FCount) then
      ListIndexOutOfBounds(AIndex);
{$ENDIF}
    if Assigned(OnBeforePutted) then
      OnBeforePutted(Self, AIndex, 1);

    var LCounted := FMeasuresValid;
    var LOldExpanded := '';
    if LCounted then
    begin
      LOldExpanded := ExpandedStrings[AIndex];
    end;

    with FItems^[AIndex] do
    begin
      Include(Flags, sfExpandedLengthUnknown);
      Exclude(Flags, sfHasTabs);
      Exclude(Flags, sfHasNoTabs);
      Exclude(Flags, sfEmptyLine);
      TextLine := AValue;
      Include(Flags, sfLineStateModified);
    end;

    NoteDirty(AIndex, AIndex);

    // 새 폭을 먼저 더한다 — 같은 폭으로 바뀌는 흔한 경우에 최대 줄이 잠깐 0개가 되어 폭을 다시 고르는 일이 없다.
    if LCounted then
    begin
      CountLine(ConvertTabs(AValue, FTabWidth, LHasTabs, FColumns), 1);
      CountLine(LOldExpanded, -1);
    end;

    if Assigned(FOnPutted) then
      FOnPutted(Self, AIndex, 1);
  end;
end;

procedure TTextEditorLines.DoTrimTrailingSpaces(const AIndex: Integer);
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if IsValidIndex(AIndex) then
{$ENDIF}
  begin
    var LCounted := FMeasuresValid;
    var LOldExpanded := '';
    if LCounted then
    begin
      LOldExpanded := ExpandedStrings[AIndex];
    end;

    NoteDirty(AIndex, AIndex);

    with FItems^[AIndex] do
    begin
      TextLine := Vcl.TextEditor.Utils.TrimRight(TextLine);
      // 펼친 길이가 짧아졌다 — 남겨 두면 ExpandedStringLengths 가 옛 길이를 읽는다.
      Include(Flags, sfExpandedLengthUnknown);
    end;

    if LCounted then
    begin
      CountLine(ExpandedStrings[AIndex], 1);
      CountLine(LOldExpanded, -1);
    end;

  end;
end;

procedure TTextEditorLines.EndUpdate;
begin
  Dec(FUpdateCount);

  if FUpdateCount = 0 then
    SetUpdateState(False);
end;

procedure TTextEditorLines.SetRanges(const AIndex: Integer; const ARange: TTextEditorLinesRange);
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex >= FCount) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}

  FItems^[AIndex].Range := ARange;
end;

procedure TTextEditorLines.SetCapacity(AValue: Integer);
begin
  if AValue < Count then
    raise EListError.Create(STextEditorInvalidCapacity);

  if AValue <> FCapacity then
  begin
    ReallocMem(FItems, NativeInt(AValue) * NativeInt(TEXT_EDITOR_STRING_RECORD_SIZE));
    FCapacity := AValue;
  end;

  if (FCapacity > 0) and not Assigned(FItems) then
    OutOfMemoryError;
end;

procedure TTextEditorLines.SetCommaText(const AValue: string);
var
  LPValue: PChar;
  LDelimiter, LQuoteChar: Char;
  LText: string;
  LPStart: PChar;
begin
  NoteAllDirty;

  BeginUpdate;
  try
    Clear;

    LPValue := PChar(AValue);

    while (LPValue^ in [#1..' ']) do
      LPValue := NextChar(LPValue);

    LDelimiter := ',';
    LQuoteChar := '"';

    while LPValue^ <> #0 do
    begin
      if (LPValue^ = LQuoteChar) and (LQuoteChar <> #0) then
        LText := AnsiExtractQuotedStr(LPValue, LQuoteChar)
      else
      begin
        LPStart := LPValue;

        while (LPValue^ > ' ') and (LPValue^ <> LDelimiter) do
          LPValue := NextChar(LPValue);

        SetString(LText, LPStart, LPValue - LPStart);
      end;

      Add(LText);

      while (LPValue^ in [#1..' ']) do
        LPValue := NextChar(LPValue);

      if LPValue^ = LDelimiter then
      begin
        LPStart := LPValue;

        if NextChar(LPStart)^ = #0 then
          Add('');

        repeat
          LPValue := NextChar(LPValue);
        until not (LPValue^ in [#1..' ']);
      end;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TTextEditorLines.SetEncoding(const AValue: System.SysUtils.TEncoding);
begin
  FEncoding := AValue;

  SetUnknownCharHigh;
end;

procedure TTextEditorLines.SetTabWidth(const AValue: Integer);
begin
  if FTabWidth <> AValue then
  begin
    FTabWidth := AValue;
    InvalidateMeasures;

    for var LIndex := 0 to FCount - 1 do
    with FItems^[LIndex] do
    begin
      ExpandedLength := -1;
      Exclude(Flags, sfHasNoTabs);
      Include(Flags, sfExpandedLengthUnknown);
    end;
  end;
end;

procedure TTextEditorLines.SetText(const AValue: string);
var
  LLength: Integer;
  LPValue, LPLastChar, LPStartValue: PChar;
begin
  NoteAllDirty;

  if Assigned(FOnBeforeSetText) then
    FOnBeforeSetText(Self);

  BeginUpdate;
  try
    Clear;
    InvalidateMeasures;

    LLength := AValue.Length;

    if LLength > 0 then
    begin
      LPValue := @AValue[1];
      LPLastChar := @AValue[LLength];

      while LPValue <= LPLastChar do
      begin
        LPStartValue := LPValue;

        while LPValue <= LPLastChar do
        if IsLineTerminatorCharacter(LPValue^) then
          Break
        else
          Inc(LPValue);

        if FCount = FCapacity then
          Grow;

        with FItems^[FCount] do
        begin
          Pointer(TextLine) := nil;

          if LPValue = LPStartValue then
            TextLine := ''
          else
            SetString(TextLine, LPStartValue, LPValue - LPStartValue);

          Range := nil;
          ExpandedLength := -1;
          Flags := [sfExpandedLengthUnknown];
          OriginalLineNumber := FCount;

          Inc(FCount);

          if LPValue^ = TControlCharacters.CarriageReturn then
          begin
            Inc(LPValue);
            Include(Flags, sfLineBreakCR);
          end;

          if LPValue^ = TControlCharacters.Linefeed then
          begin
            Inc(LPValue);
            Include(Flags, sfLineBreakLF);
          end;
        end;
      end;

      TakeLineBreak;
    end;
  finally
    EndUpdate;
  end;

  if Assigned(FOnInserted) then
    FOnInserted(Self, 0, FCount);

  if Assigned(FOnChange) then
    FOnChange(Self);

  if Assigned(FOnAfterSetText) then
    FOnAfterSetText(Self);
end;

procedure TTextEditorLines.SetUpdateState(AUpdating: Boolean);
begin
  if AUpdating then
  begin
    if Assigned(FOnChanging) then
      FOnChanging(Self);
  end
  else
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

end.
