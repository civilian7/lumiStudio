/// <summary>
///   The shared path for exporting to a file anything that can be printed (<see cref="IPrintable"/>).
/// </summary>
/// <remarks>
///   Warning: the purpose of this unit is to make a single choke point that exporting must pass.
///   It is not because formats multiply: if each app writes files with its own code, global rules such as the
///   stamp (watermark) and output permission silently drop out on that path only. Printing passes through
///   <c>TPrintJob.Print</c> alone and is therefore already covered, but exporting was open; blocking printing
///   while letting a PNG go out is meaningless as a policy.
///
///   <para>Warning: when <see cref="TPrintExport.Execute"/> builds the page information, it goes through
///   <c>TPrintJob.PageInfoFromPrinter</c>, which asks for output permission and settles the effective stamp.
///   A filter only has to get pages through <see cref="TPrintExport.RenderPage"/> and the stamp is already on
///   them.</para>
///
///   <para>Warning: a filter that is not raster (vector PDF and the like) renders by itself but must draw
///   <c>AContext.PageInfo.Watermark</c>; that value is already settled and is not decided again. The PDF
///   filters (<c>Vcl.Report</c>, <c>Vcl.PrintPdf</c>) do so: they take pages through
///   <c>TD2DPageRecorder</c>, writing text as text and lines and surfaces as vectors, and get the stamp too.</para>
/// </remarks>
unit Vcl.PrintExport;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.Graphics,
  Vcl.Printers;
{$ENDREGION}

type
  /// <summary>Everything needed for one export.</summary>
  TPrintExportContext = record
    /// <summary>The document to export.</summary>
    Doc: IPrintable;
    /// <summary>Job settings such as margins and title.</summary>
    Options: TPrintOptions;
    /// <summary>Page information. Carries the stamp already settled.</summary>
    PageInfo: TPrintPageInfo;
    /// <summary>Total page count.</summary>
    PageCount: Integer;
    /// <summary>First page to export (from 1).</summary>
    FromPage: Integer;
    /// <summary>Last page to export.</summary>
    ToPage: Integer;
    /// <summary>File path the user chose.</summary>
    FileName: string;
    /// <summary>Rendering resolution (dpi). For a vector filter (PDF) it is the resolution of the parts inserted as
/// images instead.</summary>
    Dpi: Integer;

    /// <summary>Sets <c>FromPage</c> and <c>ToPage</c> from the job's range and odd/even setting. Call after filling
/// <c>PageCount</c>.</summary>
    /// <returns><c>True</c> if there are pages to output.</returns>
    /// <remarks>Same rule as printing (<c>TPrintJob.PageSequence</c>). Copies and collation have no meaning for a
    /// file and are ignored.</remarks>
    function TakeRange: Boolean;
    /// <summary>Whether this page within the range is output; pages in between are skipped for odd-only or
/// even-only output.</summary>
    /// <param name="APageNo">Page number (from 1).</param>
    function HasPage(APageNo: Integer): Boolean;

    /// <summary>The actual path where this page is saved.</summary>
    /// <param name="APageNo">Page number (from 1).</param>
    /// <returns>For a single page, <c>FileName</c> as is; for several, the form <c>name_001.png</c>.</returns>
    /// <remarks>
    ///   Warning: several pages are not overwritten under one name; without numbering only the last page would
    ///   remain and the rest would silently disappear.
    /// </remarks>
    function PageFileName(APageNo: Integer): string;
  end;

  /// <summary>A way of exporting to one file format.</summary>
  /// <remarks>
  ///   Warning: an implementation registers itself in the <c>initialization</c> of its own unit with
  ///   <see cref="TPrintExport.RegisterFilter"/>; then it appears by itself in the export list of any app that
  ///   links that unit.
  /// </remarks>
  IPrintExportFilter = interface
    ['{9B2D4E17-83C6-4A05-B7F1-2E64D0A93C58}']
    /// <summary>Name shown in menus and lists ('Image (PNG)').</summary>
    function Caption: string;
    /// <summary>Default extension ('.png'), including the dot.</summary>
    function Extension: string;
    /// <summary>One filter line for the save dialog ('PNG image (*.png)|*.png').</summary>
    function DialogFilter: string;
    /// <summary>Actually writes the file.</summary>
    /// <param name="AContext">Document, page, path, resolution.</param>
    /// <returns>Number of files actually written.</returns>
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

  /// <summary>Implemented as well by filters that do not accept every document. A filter without it is considered
/// to accept every document.</summary>
  IPrintExportDocumentFilter = interface
    ['{5E0C7B32-6A1D-4F98-9C42-D1B7305E8A64}']
    /// <summary>Checks whether this document can be exported.</summary>
    function Accepts(const ADoc: IPrintable): Boolean;
  end;

  /// <summary>Implemented as well by filters that have something to ask the user before saving (a PDF password and
/// the like).</summary>
  /// <remarks>Called only when exporting through a dialog; saving from code (<c>SaveToFile</c>) asks
  /// nothing.</remarks>
  IPrintExportAskFilter = interface
    ['{7C1A5D92-0E4B-4B3F-9D61-52A8F0C3E7B4}']
    /// <summary>The filter that will save as asked. <c>nil</c> if the user gives up.</summary>
    function Ask(AOwner: TComponent): IPrintExportFilter;
  end;

  /// <summary>The registry of export filters, and the single path that exporting passes through.</summary>
  TPrintExport = class
  strict private
    class var FFilters: TArray<IPrintExportFilter>;
    class function  Run(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const APageInfo: TPrintPageInfo; const AFileName: string;
      ADpi: Integer): Integer; static;
  public
    /// <summary>Registers a filter. Overwrites an existing one with the same extension.</summary>
    /// <param name="AFilter">The filter to register. Does nothing if <c>nil</c>.</param>
    class procedure RegisterFilter(const AFilter: IPrintExportFilter); static;

    /// <summary>Removes a registered filter, for when the package holding the filter is unloaded first.</summary>
    /// <param name="AFilter">The very filter that was registered. Does nothing if it was replaced by
    /// another.</param>
    class procedure UnregisterFilter(const AFilter: IPrintExportFilter); static;

    /// <summary>Number of registered filters.</summary>
    /// <returns>Filter count.</returns>
    class function  Count: Integer; static;

    /// <summary>Gets a filter by index.</summary>
    /// <param name="AIndex">Zero-based index.</param>
    /// <returns>The filter. <c>nil</c> if out of range.</returns>
    class function  Filter(AIndex: Integer): IPrintExportFilter; static;

    /// <summary>Finds a filter by extension.</summary>
    /// <param name="AExt">Extension ('.png'; with or without the dot).</param>
    /// <returns>The index. <c>-1</c> if none.</returns>
    class function  IndexOfExtension(const AExt: string): Integer; static;

    /// <summary>Indexes of the filters that accept this document.</summary>
    /// <param name="ADoc">The document to export.</param>
    /// <returns>Indexes in registration order.</returns>
    class function  FiltersFor(const ADoc: IPrintable): TArray<Integer>; static;

    /// <summary>A combined filter string that can be put into a save dialog as is.</summary>
    /// <returns>The form <c>'PNG image (*.png)|*.png|...'</c>. Empty string if nothing is registered.</returns>
    /// <remarks>
    ///   Warning: the dialog's <c>FilterIndex</c> is 1-based; to match the order obtained here, pass
    ///   <c>FilterIndex - 1</c> to <see cref="Filter"/>.
    /// </remarks>
    class function  DialogFilterText: string; static;

    /// <summary>Exports the document to a file.</summary>
    /// <param name="AIndex">Index of the filter to use.</param>
    /// <param name="ADoc">The document to export.</param>
    /// <param name="AOptions">Job settings such as margins and title.</param>
    /// <param name="AFileName">Path to save to.</param>
    /// <param name="ADpi">Rendering resolution. Default 150 (for screen). 300 for print originals.</param>
    /// <returns>Number of files actually written. 0 means there was nothing to export.</returns>
    /// <remarks>
    ///   Warning: every export must go through this function. It builds the page information here, asking for
    ///   output permission and settling the stamp; calling a filter directly skips that check.
    /// </remarks>
    class function  Execute(AIndex: Integer; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const AFileName: string;
      ADpi: Integer = 150): Integer; overload; static;
    /// <summary>Takes the filter directly (the one <see cref="IPrintExportAskFilter"/> returned).</summary>
    class function  Execute(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const AFileName: string;
      ADpi: Integer = 150): Integer; overload; static;

    /// <summary>
    ///   Exports the document to a file without a dialog and independent of the printer. The file extension decides
    ///   the format.
    /// </summary>
    /// <param name="ADoc">The document to export (printing of a control such as a grid works too).</param>
    /// <param name="AFileName">Path to save to. The extension (<c>.pdf</c>, <c>.png</c>...) picks the filter.</param>
    /// <param name="AOptions">Job settings such as margins, title and page range.</param>
    /// <param name="APaperWidthMM">Paper width (mm). If 0, the paper the document knows, else A4 portrait.</param>
    /// <param name="APaperHeightMM">Paper height (mm). For landscape give the larger width
    /// (A4 landscape = 297, 210).</param>
    /// <param name="ADpi">Rendering resolution. Default 150.</param>
    /// <returns>Number of files actually written. 0 if there is no filter for the extension or no page to
    /// export.</returns>
    /// <remarks>
    ///   Warning: <see cref="Execute"/> puts a document without its own paper on the paper of the currently chosen
    ///   printer, so changing printers changes the file. This function does not read the printer, so it produces
    ///   the same file on any computer.
    ///   Warning: the PDF filter is registered by <c>Vcl.Report</c>; an app that does not use that unit has no PDF
    ///   filter (using <c>Vcl.Report.SavePrintableToPdf</c> brings it in by itself).
    ///   Warning: PDF is vector by default (text can be searched and copied). To put pages in as images, add
    ///   <c>peoRasterPages</c> to <c>AOptions.ExportOptions</c>; <c>ADpi</c> is then the page image resolution.
    /// </remarks>
    class function  SaveToFile(const ADoc: IPrintable; const AFileName: string;
      const AOptions: TPrintOptions; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0;
      ADpi: Integer = 150): Integer; overload; static;
    /// <summary>Same as above, but exports with the given filter instead of by extension.</summary>
    /// <param name="AIndex">Index of the filter to use (<see cref="IndexOfExtension"/>).</param>
    class function  SaveToFile(AIndex: Integer; const ADoc: IPrintable; const AFileName: string;
      const AOptions: TPrintOptions; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0;
      ADpi: Integer = 150): Integer; overload; static;

    /// <summary>Renders one page into a bitmap (the caller frees it).</summary>
    /// <param name="AContext">The export context.</param>
    /// <param name="APageNo">Page number (from 1).</param>
    /// <returns>The rendered bitmap. <c>nil</c> on failure.</returns>
    /// <remarks>
    ///   Warning: raster filters must get pages through this; it takes the same render path as printing, so the
    ///   stamp is already on the page and screen, paper and file do not diverge.
    /// </remarks>
    class function  RenderPage(const AContext: TPrintExportContext;
      APageNo: Integer): TBitmap; static;
  end;

resourcestring
  SPrintExportNoFilterFormat = '%s 파일로 내보낼 필터가 없습니다. PDF, Excel, 한글은 Vcl.Report 유닛을 uses 에 넣으면 등록됩니다';
  SPrintExportNoPages = '내보낼 페이지가 없습니다';
  SPrintExportDoneFormat = '내보내기 완료: %s (%d 개 파일, %ddpi)';
  SPrintExportImagePngCaption = '이미지 (PNG)';
  SPrintExportDialogFilter = 'PNG 이미지 (*.png)|*.png';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.IOUtils,
  Vcl.Wic,
  System.Log,
  System.Lang;
{$ENDREGION}

const
  CLogicalPPI = 96;

type
  /// <summary>페이지를 PNG 로 굽는 기본 필터. 여러 장이면 연번 파일이 된다.</summary>
  TPrintPngExportFilter = class(TInterfacedObject, IPrintExportFilter)
  public
    function Caption: string;
    function Extension: string;
    function DialogFilter: string;
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

{$REGION 'TPrintExportContext'}

function TPrintExportContext.TakeRange: Boolean;
begin
  FromPage := Max(1, Options.FromPage);
  ToPage := PageCount;
  if (Options.ToPage > 0) and (Options.ToPage < ToPage) then
  begin
    ToPage := Options.ToPage;
  end;

  { 양 끝은 실제로 내는 쪽에 맞춘다 — 파일이 한 장인지(번호를 붙일지)를 이 값으로 가른다. }
  while (FromPage <= ToPage) and not HasPage(FromPage) do
  begin
    Inc(FromPage);
  end;

  while (FromPage <= ToPage) and not HasPage(ToPage) do
  begin
    Dec(ToPage);
  end;

  Result := FromPage <= ToPage;
end;

function TPrintExportContext.HasPage(APageNo: Integer): Boolean;
begin
  Result := Options.InPageSet(APageNo);
end;

function TPrintExportContext.PageFileName(APageNo: Integer): string;
begin
  if ToPage <= FromPage then
  begin
    Result := FileName;

    Exit;
  end;

  Result := TPath.Combine(TPath.GetDirectoryName(FileName),
    Format('%s_%.3d%s', [TPath.GetFileNameWithoutExtension(FileName), APageNo,
      TPath.GetExtension(FileName)]));
end;

{$ENDREGION}

{$REGION 'TPrintExport'}

class procedure TPrintExport.RegisterFilter(const AFilter: IPrintExportFilter);
begin
  if not Assigned(AFilter) then
  begin
    Exit;
  end;

  var LIndex := IndexOfExtension(AFilter.Extension);
  if LIndex >= 0 then
  begin
    FFilters[LIndex] := AFilter;

    Exit;
  end;

  FFilters := FFilters + [AFilter];
end;

class procedure TPrintExport.UnregisterFilter(const AFilter: IPrintExportFilter);
begin
  for var I := High(FFilters) downto 0 do
  begin
    if FFilters[I] = AFilter then
    begin
      Delete(FFilters, I, 1);
    end;
  end;
end;

class function TPrintExport.Count: Integer;
begin
  Result := Length(FFilters);
end;

class function TPrintExport.Filter(AIndex: Integer): IPrintExportFilter;
begin
  Result := nil;

  if (AIndex >= 0) and (AIndex < Length(FFilters)) then
  begin
    Result := FFilters[AIndex];
  end;
end;

class function TPrintExport.IndexOfExtension(const AExt: string): Integer;
begin
  Result := -1;

  var LExt := AExt;
  if (LExt <> '') and (LExt[1] <> '.') then
  begin
    LExt := '.' + LExt;
  end;

  for var I := 0 to High(FFilters) do
  begin
    if SameText(FFilters[I].Extension, LExt) then
    begin
      Result := I;

      Exit;
    end;
  end;
end;

class function TPrintExport.FiltersFor(const ADoc: IPrintable): TArray<Integer>;
begin
  Result := nil;

  for var I := 0 to High(FFilters) do
  begin
    var Choosy: IPrintExportDocumentFilter;
    if not Supports(FFilters[I], IPrintExportDocumentFilter, Choosy) or Choosy.Accepts(ADoc) then
    begin
      Result := Result + [I];
    end;
  end;
end;

class function TPrintExport.DialogFilterText: string;
begin
  Result := '';

  for var I := 0 to High(FFilters) do
  begin
    if Result <> '' then
    begin
      Result := Result + '|';
    end;

    Result := Result + FFilters[I].DialogFilter;
  end;
end;

class function TPrintExport.RenderPage(const AContext: TPrintExportContext;
  APageNo: Integer): TBitmap;
begin
  Result := nil;

  if not Assigned(AContext.Doc) or AContext.PageInfo.PageRect.IsEmpty then
  begin
    Exit;
  end;

  var LInfo := TPrintJob.PageInfoForPage(AContext.Doc, AContext.PageInfo, APageNo);
  var LScale := Max(1, AContext.Dpi) / CLogicalPPI;
  var LW := Max(1, Round(LInfo.PageRect.Width * LScale));
  var LH := Max(1, Round(LInfo.PageRect.Height * LScale));

  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(LW, LH);
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(Rect(0, 0, LW, LH));

    { 주의: 인쇄와 같은 경로다 — 도장은 여기서 저절로 얹힌다.
      주의: 그리지 못했으면 쪽을 내지 않는다(nil) — 결과를 버리면 GDI 로 칠한 바탕(알파 0)만 남아 완전히 투명한 PNG 가
      성공으로 나갔다. }
    if not TPrintJob.RenderPageToDC(AContext.Doc, LInfo, Result.Canvas.Handle,
      CLogicalPPI * LScale) then
    begin
      FreeAndNil(Result);
    end;
  except
    { 곧바로 raise 하므로 nil 대입은 쓰일 길이 없다(H2077). Free 만 하고 던진다. }
    Result.Free;
    raise;
  end;
end;

class function TPrintExport.Execute(AIndex: Integer; const ADoc: IPrintable;
  const AOptions: TPrintOptions; const AFileName: string; ADpi: Integer): Integer;
begin
  Result := Execute(Filter(AIndex), ADoc, AOptions, AFileName, ADpi);
end;

class function TPrintExport.Execute(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
  const AOptions: TPrintOptions; const AFileName: string; ADpi: Integer): Integer;
begin
  Result := 0;

  var LFilter := AFilter;
  if not Assigned(LFilter) or not Assigned(ADoc) or (AFileName = '') then
  begin
    Exit;
  end;

  { 주의: 여기서 출력 권한을 묻고 도장이 확정된다(PageInfoFromPrinter → EffectiveWatermark).
    필터가 스스로 지면 정보를 짓지 않게 하는 이유가 이것이다. }
  { the document's own paper; one that has none goes on the printer's, as the preview shows it }
  var LWidthMM, LHeightMM: Single;
  var LPageInfo := if TPrintJob.DocPaper(ADoc, LWidthMM, LHeightMM) then TPrintJob.PageInfoForDoc(ADoc, AOptions)
    else TPrintJob.PageInfoFromPrinter(AOptions);

  Result := Run(LFilter, ADoc, AOptions, LPageInfo, AFileName, ADpi);
end;

class function TPrintExport.SaveToFile(const ADoc: IPrintable; const AFileName: string;
  const AOptions: TPrintOptions; APaperWidthMM, APaperHeightMM: Single; ADpi: Integer): Integer;
begin
  var LIndex := IndexOfExtension(TPath.GetExtension(AFileName));
  if LIndex < 0 then
  begin
    // 돌려주는 0 만으로는 까닭을 알 수 없다.
    TLog.Instance.Warn(SRes(@SPrintExportNoFilterFormat, [TPath.GetExtension(AFileName)]), 'PRINT');
  end;

  Result := SaveToFile(LIndex, ADoc, AFileName, AOptions,
    APaperWidthMM, APaperHeightMM, ADpi);
end;

class function TPrintExport.SaveToFile(AIndex: Integer; const ADoc: IPrintable; const AFileName: string;
  const AOptions: TPrintOptions; APaperWidthMM, APaperHeightMM: Single; ADpi: Integer): Integer;
begin
  Result := 0;

  var LFilter := Filter(AIndex);
  if not Assigned(LFilter) or not Assigned(ADoc) or (AFileName = '') then
  begin
    Exit;
  end;

  { 주의: 프린터를 읽지 않는다 — 정해 준 용지, 없으면 문서의 용지, 그것도 없으면 A4 다. 출력 권한과 도장은
    이 길에서도 같은 곳(BuildPageInfo)에서 정해진다. }
  var LPageInfo := if (APaperWidthMM > 0) and (APaperHeightMM > 0) then
    TPrintJob.PageInfoFromPaperMM(APaperWidthMM, APaperHeightMM, AOptions)
    else TPrintJob.PageInfoForDoc(ADoc, AOptions);

  Result := Run(LFilter, ADoc, AOptions, LPageInfo, AFileName, ADpi);
end;

class function TPrintExport.Run(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
  const AOptions: TPrintOptions; const APageInfo: TPrintPageInfo; const AFileName: string;
  ADpi: Integer): Integer;
begin
  Result := 0;

  var LFilter := AFilter;
  var LContext := Default(TPrintExportContext);
  LContext.Doc := ADoc;
  LContext.Options := AOptions;
  LContext.PageInfo := APageInfo;
  LContext.PageInfo.Purpose := ppExport;
  LContext.PageCount := ADoc.PreparePrint(LContext.PageInfo);

  if LContext.PageCount <= 0 then
  begin
    TLog.Instance.Info(SRes(@SPrintExportNoPages), 'PRINT');

    Exit;
  end;

  LContext.PageInfo.PageCount := LContext.PageCount;
  { 주의: 쪽 범위는 인쇄와 같은 규칙이다(TPrintJob.PageSequence) — 늘 전 쪽을 내면 2~3쪽을 고른 내보내기가 전 쪽을
    썼다. 파일 번호는 쪽 번호를 따른다. }
  if not LContext.TakeRange then
  begin
    TLog.Instance.Info(SRes(@SPrintExportNoPages), 'PRINT');

    Exit;
  end;

  LContext.FileName := AFileName;
  LContext.Dpi := Max(1, ADpi);

  Result := LFilter.Execute(LContext);
  TLog.Instance.Info(SRes(@SPrintExportDoneFormat, [LFilter.Caption, Result, LContext.Dpi]), 'PRINT');
end;

{$ENDREGION}

{$REGION 'TPrintPngExportFilter'}

function TPrintPngExportFilter.Caption: string;
begin
  Result := SRes(@SPrintExportImagePngCaption);
end;

function TPrintPngExportFilter.Extension: string;
begin
  Result := '.png';
end;

function TPrintPngExportFilter.DialogFilter: string;
begin
  Result := SRes(@SPrintExportDialogFilter);
end;

function TPrintPngExportFilter.Execute(const AContext: TPrintExportContext): Integer;
begin
  Result := 0;

  for var I := AContext.FromPage to AContext.ToPage do
  begin
    if not AContext.HasPage(I) then
    begin
      Continue;
    end;

    var LBmp := TPrintExport.RenderPage(AContext, I);
    if not Assigned(LBmp) then
    begin
      Continue;
    end;

    // 주의: 저장한 것만 센다 — 없는 폴더·읽기 전용·열린 파일이면 파일이 없는데도 쪽수를 돌려 성공으로 안내했다.
    var LSaved := False;
    try
      LSaved := TWic.SaveToFile(LBmp, AContext.PageFileName(I), wfPng);
    finally
      LBmp.Free;
    end;

    if LSaved then
    begin
      Inc(Result);
    end;
  end;
end;

{$ENDREGION}

var
  PrintExportResStrings: array[0..4] of TResStringItem;

initialization
  PrintExportResStrings[0].Res := @SPrintExportNoPages; PrintExportResStrings[0].Name := 'SPrintExportNoPages';
  PrintExportResStrings[1].Res := @SPrintExportDoneFormat; PrintExportResStrings[1].Name := 'SPrintExportDoneFormat';
  PrintExportResStrings[2].Res := @SPrintExportImagePngCaption; PrintExportResStrings[2].Name := 'SPrintExportImagePngCaption';
  PrintExportResStrings[3].Res := @SPrintExportDialogFilter; PrintExportResStrings[3].Name := 'SPrintExportDialogFilter';
  PrintExportResStrings[4].Res := @SPrintExportNoFilterFormat; PrintExportResStrings[4].Name := 'SPrintExportNoFilterFormat';
  RegisterLangStrings('Vcl.PrintExport', PrintExportResStrings);
  { 주의: 이 유닛을 링크한 앱은 PNG 내보내기를 자동으로 얻는다. }
  TPrintExport.RegisterFilter(TPrintPngExportFilter.Create);

finalization
  UnregisterLangStrings(PrintExportResStrings);

end.
