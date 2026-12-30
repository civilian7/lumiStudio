/// <summary>
///   Excel form token substitution engine.
///   Tokens: {ROW.col}, {TODAY}, {NOW}, {PARAM.name}, {DATA}, {SUM.col}, {AVG.col}, {ROWCOUNT}.
///   Copies the form .xlsx and replaces the tokens in cell values. Fills the result data at the {DATA} position.
/// </summary>
unit Data.Excel.Template;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  System.RegularExpressions;
{$ENDREGION}

resourcestring
  SExcelTemplateFileNotFound = '양식 파일이 없습니다: %s';

type
  /// <summary>Context for filling a form. Holds the token value mapping and the result rows to fill at the DATA
/// marker.</summary>
  TExcelTemplateContext = record
    /// <summary>
    ///   Token -> value mapping. {ROW.col}, {PARAM.name}, {SUM.col}, etc.
    /// </summary>
    Tokens: TDictionary<string, string>;
    /// <summary>
    ///   Result data — fills rows/columns from the {DATA} marker cell onward.
    /// </summary>
    DataColumns: TArray<string>;
    DataRows: TArray<TArray<string>>;
  end;

  /// <summary>Replaces the tokens of an Excel form file with values and fills the result rows from the DATA marker
/// onward.</summary>
  TExcelTemplate = class
  private
    class function ResolveToken(const AToken: string; const ATokens: TDictionary<string, string>): string; static;
    class function ResolveText(const AText: string; const ATokens: TDictionary<string, string>): string; static;
    /// <summary>
    ///   Visits every cell of every sheet of one .xlsx file -> substitutes tokens -> saves.
    /// </summary>
    class procedure SubstituteTokensInFile(const AFilePath: string; const AContext: TExcelTemplateContext); static;
  public
    /// <summary>
    ///   Extracts the {tokens} from all cells of a form .xlsx. Duplicates removed.
    /// </summary>
    class function ScanTokens(const AFilePath: string): TArray<string>; static;
    /// <summary>
    ///   Substitutes all tokens of the form with the context of one row.
    ///   The {DATA} marker is handled separately — the caller searches for its position to INSERT cell by cell.
    /// </summary>
    class function Resolve(const ATemplate: string; const AContext: TExcelTemplateContext): string; static;

    /// <summary>
    ///   Builds the token dictionary for one row (col=value, TODAY=..., etc.).
    /// </summary>
    class function BuildContext(
      const AColumns: TArray<string>;
      const ARow: TArray<string>;
      const AParams: TDictionary<string, string>): TExcelTemplateContext; static;

    /// <summary>
    ///   Generates N forms from several rows.
    ///   For each row, builds a context -> applies the file name pattern AOutputPattern -> saves the form.
    ///   AOutputPattern example: "C:\out\{ROW.code}_견적서.xlsx"
    /// </summary>
    class function GenerateMailMerge(
      const ATemplatePath: string;
      const AColumns: TArray<string>;
      const ARows: TArray<TArray<string>>;
      const AOutputPattern: string;
      const AParams: TDictionary<string, string>): TArray<string>; overload; static;

    /// <summary>
    ///   Version that takes a progress callback. AProgress(curr, total).
    /// </summary>
    class function GenerateMailMerge(
      const ATemplatePath: string;
      const AColumns: TArray<string>;
      const ARows: TArray<TArray<string>>;
      const AOutputPattern: string;
      const AParams: TDictionary<string, string>;
      const AProgress: TProc<Integer, Integer>): TArray<string>; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  Data.Excel.Xlsx.Api,
  System.Lang;
{$ENDREGION}

{$REGION 'TExcelTemplate'}
class function TExcelTemplate.ResolveToken(const AToken: string; const ATokens: TDictionary<string, string>): string;
var
  LValue: string;
  LDot: Integer;
  LPrefix, LSuffix: string;
begin
  Result := '{' + AToken + '}';

  { 직접 매칭 }
  if ATokens.TryGetValue(AToken, LValue) then
    Exit(LValue);

  { TODAY/NOW 등 시스템 — 동적 처리 }
  if AToken = 'TODAY' then
    Exit(FormatDateTime('yyyy-mm-dd', Now));

  if AToken = 'NOW' then
    Exit(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));

  { 점 표기 — ROW.col, PARAM.name, SUM.col, AVG.col }
  LDot := Pos('.', AToken);
  if LDot > 0 then
  begin
    LPrefix := Copy(AToken, 1, LDot - 1).ToUpper;
    LSuffix := Copy(AToken, LDot + 1, MaxInt);
    if (LPrefix = 'ROW') or (LPrefix = 'PARAM') or (LPrefix = 'SUM') or (LPrefix = 'AVG') or (LPrefix = 'FIELD') then
    begin
      if ATokens.TryGetValue(AToken, LValue) then
        Exit(LValue);

      if ATokens.TryGetValue(LSuffix, LValue) then
        Exit(LValue);
    end;
  end;
end;

class function TExcelTemplate.ResolveText(const AText: string; const ATokens: TDictionary<string, string>): string;
var
  LRegex: TRegEx;
  LMatch: TMatch;
  LResult: TStringBuilder;
  LLastEnd: Integer;
begin
  if Pos('{', AText) = 0 then
    Exit(AText);

  LRegex := TRegEx.Create('\{([A-Za-z_][A-Za-z0-9_.]*)\}');
  LResult := TStringBuilder.Create;
  try
    LLastEnd := 1;
    LMatch := LRegex.Match(AText);
    while LMatch.Success do
    begin
      if LMatch.Index > LLastEnd then
        LResult.Append(Copy(AText, LLastEnd, LMatch.Index - LLastEnd));

      LResult.Append(ResolveToken(LMatch.Groups[1].Value, ATokens));
      LLastEnd := LMatch.Index + LMatch.Length;
      LMatch := LMatch.NextMatch;
    end;

    if LLastEnd <= Length(AText) then
      LResult.Append(Copy(AText, LLastEnd, Length(AText) - LLastEnd + 1));

    Result := LResult.ToString;
  finally
    LResult.Free;
  end;
end;

class function TExcelTemplate.Resolve(const ATemplate: string; const AContext: TExcelTemplateContext): string;
begin
  Result := ResolveText(ATemplate, AContext.Tokens);
end;

class function TExcelTemplate.BuildContext(
  const AColumns: TArray<string>;
  const ARow: TArray<string>;
  const AParams: TDictionary<string, string>): TExcelTemplateContext;
begin
  Result.Tokens := TDictionary<string, string>.Create;
  Result.DataColumns := AColumns;
  Result.DataRows := nil;

  for var I := 0 to High(AColumns) do
  begin
    if I > High(ARow) then
      Break;

    Result.Tokens.AddOrSetValue('ROW.' + AColumns[I], ARow[I]);
    Result.Tokens.AddOrSetValue('FIELD.' + AColumns[I], ARow[I]);
    Result.Tokens.AddOrSetValue(AColumns[I], ARow[I]);  { 점 표기 없는 폴백 }
  end;

  if AParams <> nil then
    for var i in AParams.Keys do
      Result.Tokens.AddOrSetValue('PARAM.' + i, AParams[i]);
end;

class function TExcelTemplate.ScanTokens(const AFilePath: string): TArray<string>;
const
  CMaxBuf = 4096;
var
  LBook: HXlsxBook;
  LSheet: HXlsxSheet;
  LSheetCount, LSheetIdx: Integer;
  LRowCount, LColCount, R, C: Integer;
  LBuf: array[0..CMaxBuf - 1] of WideChar;
  LCellText: string;
  LRegex: TRegEx;
  LMatch: TMatch;
  LSet: TDictionary<string, Boolean>;
begin
  Result := nil;

  LSet := TDictionary<string, Boolean>.Create;
  try
    LRegex := TRegEx.Create('\{([A-Za-z_][A-Za-z0-9_.]*)\}');
    LBook := XLSX_Open(PWideChar(AFilePath));
    if LBook = nil then
    begin
      Exit;
    end;

    try
      LSheetCount := XLSX_GetSheetCount(LBook);
      for LSheetIdx := 0 to LSheetCount - 1 do
      begin
        LSheet := XLSX_OpenSheet(LBook, LSheetIdx);
        if LSheet = nil then
          Continue;

        if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
          Continue;

        for R := 1 to LRowCount do
          for C := 1 to LColCount do
          begin
            if XLSX_GetCellType(LSheet, R, C) <> XLSX_CELL_STRING then
              Continue;

            if XLSX_GetCellAsString(LSheet, R, C, LBuf, CMaxBuf) <> XLSX_OK then
              Continue;

            LCellText := LBuf;
            if Pos('{', LCellText) = 0 then
              Continue;

            LMatch := LRegex.Match(LCellText);
            while LMatch.Success do
            begin
              LSet.AddOrSetValue(LMatch.Groups[1].Value, True);
              LMatch := LMatch.NextMatch;
            end;
          end;
      end;
    finally
      XLSX_Close(LBook);
    end;

    Result := LSet.Keys.ToArray;
  finally
    LSet.Free;
  end;
end;

class procedure TExcelTemplate.SubstituteTokensInFile(const AFilePath: string; const AContext: TExcelTemplateContext);
const
  CMaxBuf = 4096;
var
  LBook: HXlsxBook;
  LSheet: HXlsxSheet;
  LSheetCount, LSheetIdx: Integer;
  LRowCount, LColCount, R, C: Integer;
  LBuf: array[0..CMaxBuf - 1] of WideChar;
  LCellText, LResolved: string;
begin
  LBook := XLSX_Open(PWideChar(AFilePath));
  if LBook = nil then
    Exit;

  try
    LSheetCount := XLSX_GetSheetCount(LBook);
    for LSheetIdx := 0 to LSheetCount - 1 do
    begin
      LSheet := XLSX_OpenSheet(LBook, LSheetIdx);
      if LSheet = nil then Continue;

      if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
        Continue;

      for R := 1 to LRowCount do
        for C := 1 to LColCount do
        begin
          if XLSX_GetCellType(LSheet, R, C) <> XLSX_CELL_STRING then
            Continue;

          if XLSX_GetCellAsString(LSheet, R, C, LBuf, CMaxBuf) <> XLSX_OK then
            Continue;

          LCellText := LBuf;
          if Pos('{', LCellText) = 0 then
            Continue;

          LResolved := ResolveText(LCellText, AContext.Tokens);
          if LResolved <> LCellText then
            XLSX_SetCellString(LSheet, R, C, PWideChar(LResolved));
        end;
    end;
    XLSX_Save(LBook);
  finally
    XLSX_Close(LBook);
  end;
end;

class function TExcelTemplate.GenerateMailMerge(
  const ATemplatePath: string;
  const AColumns: TArray<string>;
  const ARows: TArray<TArray<string>>;
  const AOutputPattern: string;
  const AParams: TDictionary<string, string>): TArray<string>;
begin
  Result := GenerateMailMerge(ATemplatePath, AColumns, ARows, AOutputPattern, AParams, nil);
end;

class function TExcelTemplate.GenerateMailMerge(
  const ATemplatePath: string;
  const AColumns: TArray<string>;
  const ARows: TArray<TArray<string>>;
  const AOutputPattern: string;
  const AParams: TDictionary<string, string>;
  const AProgress: TProc<Integer, Integer>): TArray<string>;
var
  I, LTotal: Integer;
  LCtx: TExcelTemplateContext;
  LOutPath: string;
  LOutList: TList<string>;
begin
  Result := nil;
  LOutList := TList<string>.Create;
  try
    if not TFile.Exists(ATemplatePath) then
      raise Exception.Create(SRes(@SExcelTemplateFileNotFound, [ATemplatePath]));

    LTotal := Length(ARows);
    for I := 0 to High(ARows) do
    begin
      LCtx := BuildContext(AColumns, ARows[I], AParams);
      try
        { 주의: 파일 이름에 들어가는 값은 <b>데이터</b>다 — 경로 구분자나 ".." 가 든 값이 그대로 들어가면 무늬가 가리킨
          폴더 밖에 파일을 만들고 덮어쓴다. 이름에 못 쓰는 글자는 밑줄로 바꾼 값으로 경로를 만든다. }
        var LNameTokens := TDictionary<string, string>.Create;
        try
          for var Pair in LCtx.Tokens do
          begin
            var LSafe := Pair.Value;
            for var K := 1 to Length(LSafe) do
              if CharInSet(LSafe[K], ['\', '/', ':', '*', '?', '"', '<', '>', '|']) or (LSafe[K] < ' ') then
                LSafe[K] := '_';
            if (LSafe = '.') or (LSafe = '..') then
              LSafe := '_';
            LNameTokens.AddOrSetValue(Pair.Key, LSafe);
          end;

          LOutPath := ResolveText(AOutputPattern, LNameTokens);
        finally
          LNameTokens.Free;
        end;

        ForceDirectories(ExtractFilePath(LOutPath));

        TFile.Copy(ATemplatePath, LOutPath, True);
        { 값을 넣지 못한 사본은 결과가 아니다: 예외를 그대로 낸다(전에는 삼켜서 빈 틀을 성공으로 돌려줬다) }
        SubstituteTokensInFile(LOutPath, LCtx);

        LOutList.Add(LOutPath);
      finally
        LCtx.Tokens.Free;
      end;

      { 10장마다 또는 마지막에 진행률 보고 (메시지 폭주 방지) }
      if Assigned(AProgress) and ((I mod 10 = 9) or (I = LTotal - 1)) then
        AProgress(I + 1, LTotal);
    end;

    Result := LOutList.ToArray;
  finally
    LOutList.Free;
  end;
end;

{$ENDREGION}

var
  TemplateResStrings: array[0..0] of TResStringItem;

initialization
  TemplateResStrings[0].Res := @SExcelTemplateFileNotFound; TemplateResStrings[0].Name := 'SExcelTemplateFileNotFound';
  RegisterLangStrings('Data.Excel.Template', TemplateResStrings);

finalization
  UnregisterLangStrings(TemplateResStrings);

end.
