/// <summary>
///   인쇄할 수 있는 것(<see cref="IPrintable"/>)을 <b>파일로 내보내는</b> 공용 통로.
/// </summary>
/// <remarks>
///   주의: <b>내보내기가 지나야 하는 목을 하나로 만드는 것이 이 유닛의 목적이다.</b>
///   형식이 늘어서가 아니다 — 앱마다 제 코드로 파일을 구우면 도장(워터마크)·출력 권한
///   같은 <b>전역 규칙이 그 경로에서만 조용히 빠진다</b>. 인쇄는 <c>TPrintJob.Print</c>
///   하나를 지나므로 이미 막혀 있는데, 내보내기는 뚫려 있었다 — 인쇄만 막고 PNG 로는
///   그냥 나가면 정책으로서 뜻이 없다.
///
///   <para>주의: <see cref="TPrintExport.Execute"/> 가 지면 정보를 지을 때
///   <c>TPrintJob.PageInfoFromPrinter</c> 를 태우고, 그 안에서 출력 권한을 묻고
///   유효한 도장이 정해진다. 필터는 <see cref="TPrintExport.RenderPage"/> 로 페이지를
///   받기만 하면 도장이 <b>이미 찍혀 있다</b>.</para>
///
///   <para>주의: 래스터가 아닌 필터(벡터 PDF 따위)는 스스로 굽되
///   <c>AContext.PageInfo.Watermark</c> 를 <b>반드시 그려야 한다</b> — 그 값은 이미
///   확정된 것이라 다시 판정하지 않는다. PDF 필터(<c>Vcl.Report</c>·<c>Vcl.PrintPdf</c>)가 그렇게 한다:
///   쪽을 <c>TD2DPageRecorder</c> 로 받아 글자는 글자로, 선·면은 벡터로 쓰고 도장도 같이 받는다.</para>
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
  /// <summary>한 번의 내보내기에 필요한 모든 것.</summary>
  TPrintExportContext = record
    /// <summary>내보낼 문서.</summary>
    Doc: IPrintable;
    /// <summary>여백·제목 등 잡 설정.</summary>
    Options: TPrintOptions;
    /// <summary>지면 정보. <b>도장이 이미 확정돼</b> 실려 있다.</summary>
    PageInfo: TPrintPageInfo;
    /// <summary>총 페이지 수.</summary>
    PageCount: Integer;
    /// <summary>내보낼 첫 페이지(1부터).</summary>
    FromPage: Integer;
    /// <summary>내보낼 끝 페이지.</summary>
    ToPage: Integer;
    /// <summary>사용자가 고른 파일 경로.</summary>
    FileName: string;
    /// <summary>굽는 해상도(dpi). 벡터로 쓰는 필터(PDF)에서는 그림으로 대신 넣는 부분의 해상도다.</summary>
    Dpi: Integer;

    /// <summary>잡 설정의 범위와 홀수·짝수로 <c>FromPage</c>·<c>ToPage</c> 를 정한다. <c>PageCount</c> 를 채운 뒤 부른다.</summary>
    /// <returns>낼 쪽이 있으면 <c>True</c>.</returns>
    /// <remarks>인쇄와 같은 규칙이다(<c>TPrintJob.PageSequence</c>). 매수·한 부씩은 파일에 뜻이 없어 보지 않는다.</remarks>
    function TakeRange: Boolean;
    /// <summary>범위 안의 이 쪽을 내는지 — 홀수·짝수만 낼 때 사이의 쪽은 건너뛴다.</summary>
    /// <param name="APageNo">쪽 번호(1부터).</param>
    function HasPage(APageNo: Integer): Boolean;

    /// <summary>이 페이지가 저장될 실제 경로.</summary>
    /// <param name="APageNo">페이지 번호(1부터).</param>
    /// <returns>한 장짜리면 <c>FileName</c> 그대로, 여러 장이면 <c>이름_001.png</c> 형태.</returns>
    /// <remarks>
    ///   주의: 여러 장을 <b>같은 이름으로 덮어쓰지 않는다</b> — 번호를 붙이지 않으면 마지막
    ///   장만 남고 나머지는 조용히 사라진다.
    /// </remarks>
    function PageFileName(APageNo: Integer): string;
  end;

  /// <summary>한 가지 파일 형식으로 내보내는 방법.</summary>
  /// <remarks>
  ///   주의: 구현체는 자기 유닛의 <c>initialization</c> 에서
  ///   <see cref="TPrintExport.RegisterFilter"/> 로 스스로 등록한다 — 그러면 그 유닛을
  ///   링크한 앱의 내보내기 목록에 저절로 나타난다.
  /// </remarks>
  IPrintExportFilter = interface
    ['{9B2D4E17-83C6-4A05-B7F1-2E64D0A93C58}']
    /// <summary>메뉴·목록에 보일 이름('이미지 (PNG)').</summary>
    function Caption: string;
    /// <summary>기본 확장자('.png') — 점을 포함한다.</summary>
    function Extension: string;
    /// <summary>저장 대화상자용 필터 한 줄('PNG 이미지 (*.png)|*.png').</summary>
    function DialogFilter: string;
    /// <summary>실제로 파일을 굽는다.</summary>
    /// <param name="AContext">문서·지면·경로·해상도.</param>
    /// <returns>실제로 쓴 파일 수.</returns>
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

  /// <summary>모든 문서를 받지는 않는 필터가 함께 구현합니다. 없으면 모든 문서를 받는 것으로 봅니다.</summary>
  IPrintExportDocumentFilter = interface
    ['{5E0C7B32-6A1D-4F98-9C42-D1B7305E8A64}']
    /// <summary>이 문서를 내보낼 수 있는지 봅니다.</summary>
    function Accepts(const ADoc: IPrintable): Boolean;
  end;

  /// <summary>저장하기 전에 사용자에게 물을 것이 있는 필터가 함께 구현한다(PDF 의 암호 등).</summary>
  /// <remarks>대화상자로 내보낼 때만 불린다 — 코드로 저장하는 길(<c>SaveToFile</c>)은 아무것도 묻지 않는다.</remarks>
  IPrintExportAskFilter = interface
    ['{7C1A5D92-0E4B-4B3F-9D61-52A8F0C3E7B4}']
    /// <summary>물은 대로 저장할 필터. 사용자가 그만두면 <c>nil</c>.</summary>
    function Ask(AOwner: TComponent): IPrintExportFilter;
  end;

  /// <summary>내보내기 필터 등록소이자, 내보내기가 지나는 <b>단 하나의 통로</b>.</summary>
  TPrintExport = class
  strict private
    class var FFilters: TArray<IPrintExportFilter>;
    class function  Run(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const APageInfo: TPrintPageInfo; const AFileName: string;
      ADpi: Integer): Integer; static;
  public
    /// <summary>필터를 등록합니다. 같은 확장자가 이미 있으면 덮어씁니다.</summary>
    /// <param name="AFilter">등록할 필터. <c>nil</c> 이면 아무 일도 하지 않습니다.</param>
    class procedure RegisterFilter(const AFilter: IPrintExportFilter); static;

    /// <summary>등록한 필터를 뺍니다 — 필터를 가진 패키지가 먼저 내려갈 때.</summary>
    /// <param name="AFilter">등록했던 바로 그 필터. 다른 것으로 바뀌었으면 아무 일도 하지 않습니다.</param>
    class procedure UnregisterFilter(const AFilter: IPrintExportFilter); static;

    /// <summary>등록된 필터 수.</summary>
    /// <returns>필터 개수.</returns>
    class function  Count: Integer; static;

    /// <summary>인덱스로 필터를 얻습니다.</summary>
    /// <param name="AIndex">0부터의 인덱스.</param>
    /// <returns>필터. 범위를 벗어나면 <c>nil</c>.</returns>
    class function  Filter(AIndex: Integer): IPrintExportFilter; static;

    /// <summary>확장자로 필터를 찾습니다.</summary>
    /// <param name="AExt">확장자('.png' — 점 유무는 가리지 않습니다).</param>
    /// <returns>인덱스. 없으면 <c>-1</c>.</returns>
    class function  IndexOfExtension(const AExt: string): Integer; static;

    /// <summary>이 문서를 받는 필터의 인덱스들.</summary>
    /// <param name="ADoc">내보낼 문서.</param>
    /// <returns>등록한 순서의 인덱스.</returns>
    class function  FiltersFor(const ADoc: IPrintable): TArray<Integer>; static;

    /// <summary>저장 대화상자에 그대로 넣을 수 있는 합친 필터 문자열.</summary>
    /// <returns><c>'PNG 이미지 (*.png)|*.png|...'</c> 형태. 등록이 없으면 빈 문자열.</returns>
    /// <remarks>
    ///   주의: 대화상자의 <c>FilterIndex</c> 는 <b>1부터</b>다 — 여기서 얻은 순서와 맞추려면
    ///   <c>FilterIndex - 1</c> 을 <see cref="Filter"/> 에 넘긴다.
    /// </remarks>
    class function  DialogFilterText: string; static;

    /// <summary>문서를 파일로 내보냅니다.</summary>
    /// <param name="AIndex">쓸 필터의 인덱스.</param>
    /// <param name="ADoc">내보낼 문서.</param>
    /// <param name="AOptions">여백·제목 등 잡 설정.</param>
    /// <param name="AFileName">저장할 경로.</param>
    /// <param name="ADpi">굽는 해상도. 기본 150(화면용). 인쇄 원고는 300.</param>
    /// <returns>실제로 쓴 파일 수. 0 이면 내보낼 것이 없었습니다.</returns>
    /// <remarks>
    ///   주의: <b>모든 내보내기는 이 함수를 지나야 한다.</b> 여기서 지면 정보를 지으며
    ///   출력 권한을 묻고 도장을 확정한다 — 필터를 직접 부르면 그 검사를 건너뛴다.
    /// </remarks>
    class function  Execute(AIndex: Integer; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const AFileName: string;
      ADpi: Integer = 150): Integer; overload; static;
    /// <summary>필터를 직접 준다(<see cref="IPrintExportAskFilter"/> 가 돌려준 것).</summary>
    class function  Execute(const AFilter: IPrintExportFilter; const ADoc: IPrintable;
      const AOptions: TPrintOptions; const AFileName: string;
      ADpi: Integer = 150): Integer; overload; static;

    /// <summary>
    ///   대화상자 없이, <b>프린터와 무관하게</b> 문서를 파일로 내보냅니다. 형식은 파일 확장자가 정합니다.
    /// </summary>
    /// <param name="ADoc">내보낼 문서(그리드 같은 컨트롤의 인쇄도 됩니다).</param>
    /// <param name="AFileName">저장할 경로. 확장자(<c>.pdf</c>·<c>.png</c>…)로 필터를 고릅니다.</param>
    /// <param name="AOptions">여백·제목·쪽 범위 등 잡 설정.</param>
    /// <param name="APaperWidthMM">용지 너비(mm). 0 이면 문서가 아는 용지, 그것도 없으면 A4 세로.</param>
    /// <param name="APaperHeightMM">용지 높이(mm). 가로 용지는 너비를 더 크게 줍니다(A4 가로 = 297, 210).</param>
    /// <param name="ADpi">굽는 해상도. 기본 150.</param>
    /// <returns>실제로 쓴 파일 수. 그 확장자의 필터가 없거나 내보낼 쪽이 없으면 0.</returns>
    /// <remarks>
    ///   주의: <see cref="Execute"/> 는 제 용지가 없는 문서를 <b>지금 고른 프린터</b>의 종이에 얹는다 — 프린터가
    ///   바뀌면 같은 파일이 달라진다. 이 함수는 프린터를 읽지 않으므로 어느 컴퓨터에서나 같은 파일이 나온다.
    ///   주의: PDF 필터는 <c>Vcl.Report</c> 가 등록한다 — 그 유닛을 쓰지 않는 앱에는 PDF 필터가 없다
    ///   (<c>Vcl.Report.SavePrintableToPdf</c> 를 쓰면 저절로 딸려 온다).
    ///   주의: PDF 는 기본이 벡터다(글자를 찾고 복사할 수 있다). 쪽을 그림으로 넣으려면
    ///   <c>AOptions.ExportOptions</c> 에 <c>peoRasterPages</c> 를 넣는다 — 그때 <c>ADpi</c> 가 쪽 그림의 해상도다.
    /// </remarks>
    class function  SaveToFile(const ADoc: IPrintable; const AFileName: string;
      const AOptions: TPrintOptions; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0;
      ADpi: Integer = 150): Integer; overload; static;
    /// <summary>위와 같되 확장자가 아니라 <b>정해 준 필터</b>로 내보냅니다.</summary>
    /// <param name="AIndex">쓸 필터의 인덱스(<see cref="IndexOfExtension"/>).</param>
    class function  SaveToFile(AIndex: Integer; const ADoc: IPrintable; const AFileName: string;
      const AOptions: TPrintOptions; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0;
      ADpi: Integer = 150): Integer; overload; static;

    /// <summary>한 페이지를 비트맵으로 굽습니다(호출자가 해제).</summary>
    /// <param name="AContext">내보내기 맥락.</param>
    /// <param name="APageNo">페이지 번호(1부터).</param>
    /// <returns>구운 비트맵. 실패하면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: 래스터 필터는 반드시 이것으로 받는다 — 인쇄와 <b>같은 렌더 경로</b>를 타므로
    ///   도장이 이미 얹혀 있고, 화면·종이·파일이 어긋나지 않는다.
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
