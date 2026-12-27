unit Reporting.Bundle;

{ Several reports as one document: their pages one after another, a cover in front that lists them. And the file such a
  bundle is kept in (.lumibundle):

    <?xml version="1.0" encoding="UTF-8"?>
    <bundle xmlns="https://lumistudio.dev/schema/report-bundle/1" version="1" title="..." cover="cover.lumireport"
      numbering="through" newSheet="true">
      <report file="quote.lumireport"/>
      <report file="terms.lumireport" title=".." enabled="false"/>
    </bundle>

  The files are beside the bundle's, unless it says where. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Fonts,
  Reporting.Data,
  Reporting.Pages,
  Reporting.Engine;
{$ENDREGION}

const
  ReportBundleNamespace = 'https://lumistudio.dev/schema/report-bundle/1';
  ReportBundleExtension = '.lumibundle';
  { the table a cover lists the reports from: number, title, page, pages }
  ReportContentsTable = 'contents';

type
  EReportBundle = class(Exception);

  { bnEach: Page and TotalPages are each report's own; bnThrough: they go through all of them. The cover is not counted }
  TReportBundleNumbering = (bnEach, bnThrough);

  { a new engine over the report's template and rows, which stay: a report is made again when a page number changes }
  TReportEngineMaker = reference to function: TReportEngine;

  TReportBundleMaker = class
  private type
    TPart = class
      Make: TReportEngineMaker;
      Title: string;
      Pages: TReportPages;
      { what it was made with }
      Before, OfAll: Integer;
      Asks: Boolean;
      destructor Destroy; override;
    end;
  private
    FCover: TPart;
    FCoverData: TReportData;
    FParts: TObjectList<TPart>;
    FNewSheet: Boolean;
    FNumbering: TReportBundleNumbering;
    FTitle: string;
    { the warnings as the reports gave them }
    FSaid: TStringList;
    function RoomOf(APart: TPart; AIsLast: Boolean): Integer;
    procedure MakePart(APart: TPart; AFonts: TReportFonts; ABefore, AOfAll: Integer);
    procedure GiveContents;
    procedure Join(AInto: TReportPages; APart: TPart; AIsLast: Boolean);
  public
    constructor Create(const ATitle: string);
    destructor Destroy; override;
    { ATitle: empty, the template's own }
    procedure Add(const AMake: TReportEngineMaker; const ATitle: string = '');
    { AData: the rows AMake's engine reads, which get the list of the reports }
    procedure SetCover(const AMake: TReportEngineMaker; AData: TReportData);
    { the pages of all; the caller frees them }
    function Run: TReportPages;
    property Numbering: TReportBundleNumbering read FNumbering write FNumbering;
    { printed on both sides, a report never begins on the back of another: an empty page after an odd number of them }
    property NewSheet: Boolean read FNewSheet write FNewSheet;
  end;

  TReportBundlePart = record
    FileName: string;
    Title: string;
    Enabled: Boolean;
  end;

  TReportBundleFile = record
    Title: string;
    Cover: string;
    Numbering: TReportBundleNumbering;
    NewSheet: Boolean;
    Parts: TArray<TReportBundlePart>;
    function ToText: string;
    procedure LoadFromText(const AText: string);
    { the files' names whole, from the folder of AFileName }
    procedure LoadFromFile(const AFileName: string);
    { a file in the folder of AFileName or under it is named from there }
    procedure SaveToFile(const AFileName: string);
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math,
  System.IOUtils,
  System.Json,
  System.Xml;
{$ENDREGION}

resourcestring
  SBundleNotOne = '리포트 묶음 파일이 아닙니다';
  SBundleEmpty = '묶음에 리포트가 없습니다';
  SBundleUntitled = '리포트 %d';

const
  NumberingNames: array[TReportBundleNumbering] of string = ('each', 'through');

{$REGION 'TReportBundleMaker'}
destructor TReportBundleMaker.TPart.Destroy;
begin
  Pages.Free;
  inherited;
end;

constructor TReportBundleMaker.Create(const ATitle: string);
begin
  inherited Create;
  FTitle := ATitle;
  FParts := TObjectList<TPart>.Create;
  FSaid := TStringList.Create;
end;

destructor TReportBundleMaker.Destroy;
begin
  FCover.Free;
  FParts.Free;
  FSaid.Free;
  inherited;
end;

procedure TReportBundleMaker.Add(const AMake: TReportEngineMaker; const ATitle: string);
begin
  var Part := TPart.Create;
  FParts.Add(Part);
  Part.Make := AMake;
  Part.Title := ATitle;
end;

procedure TReportBundleMaker.SetCover(const AMake: TReportEngineMaker; AData: TReportData);
begin
  FreeAndNil(FCover);
  FCover := TPart.Create;
  FCover.Make := AMake;
  FCoverData := AData;
end;

{ the pages it takes, the empty one after it too }
function TReportBundleMaker.RoomOf(APart: TPart; AIsLast: Boolean): Integer;
begin
  Result := APart.Pages.Count;
  if FNewSheet and not AIsLast and Odd(Result) then
    Inc(Result);
end;

procedure TReportBundleMaker.MakePart(APart: TPart; AFonts: TReportFonts; ABefore, AOfAll: Integer);
begin
  FreeAndNil(APart.Pages);
  APart.Before := ABefore;
  APart.OfAll := AOfAll;
  var Engine := APart.Make();
  try
    Engine.BundleTitle := FTitle;
    Engine.PagesBefore := ABefore;
    Engine.PagesOfAll := AOfAll;
    Engine.CountsThrough := (FNumbering = bnThrough) and (APart <> FCover);
    try
      APart.Pages := Engine.Run(AFonts);
    except
      { which of them }
      on Error: EReportCancelled do
        raise;
      on Error: Exception do
      begin
        if APart.Title <> '' then
          Error.Message := APart.Title + ': ' + Error.Message;
        raise;
      end;
    end;
    APart.Asks := Engine.AsksBundle;
  finally
    Engine.Free;
  end;

  if APart.Title = '' then
    APart.Title := APart.Pages.Title;
  if (APart.Title = '') and (APart <> FCover) then
    APart.Title := SRes(@SBundleUntitled, [FParts.IndexOf(APart) + 1]);
end;

procedure TReportBundleMaker.GiveContents;
begin
  var Root := TJsonObject.Create;
  try
    var Before := 0;
    for var I := 0 to FParts.Count - 1 do
    begin
      var Row := Root.A[ReportContentsTable].AddObject;
      Row.I['number'] := I + 1;
      Row.S['title'] := FParts[I].Title;
      Row.I['page'] := Before + 1;
      Row.I['pages'] := FParts[I].Pages.Count;
      Inc(Before, RoomOf(FParts[I], I = FParts.Count - 1));
    end;
    FCoverData.AddJson(Root);
  finally
    Root.Free;
  end;
end;

procedure TReportBundleMaker.Join(AInto: TReportPages; APart: TPart; AIsLast: Boolean);
begin
  { a font that is missing is missing in each: said once }
  for var Warning in APart.Pages.Warnings do
    if FSaid.IndexOf(Warning) < 0 then
    begin
      FSaid.Add(Warning);
      AInto.Warnings.Add(if APart.Title = '' then Warning else APart.Title + ': ' + Warning);
    end;
  AInto.Append(APart.Pages, APart.Title);
  if FNewSheet and not AIsLast and Odd(AInto.Count) then
    AInto.Pages.Add(TReportPage.Create(AInto.Pages.Last.Width, AInto.Pages.Last.Height));
end;

function TReportBundleMaker.Run: TReportPages;
begin
  if FParts.Count = 0 then
    raise EReportBundle.Create(SRes(@SBundleEmpty));

  { one set of faces: the marks of all the pages point at them }
  var Fonts := TReportFonts.Create;
  Result := TReportPages.Create(Fonts);
  Result.OwnsFonts := True;
  try
    var Total := 0;
    for var I := 0 to FParts.Count - 1 do
    begin
      MakePart(FParts[I], Fonts, Total, 1);
      Inc(Total, RoomOf(FParts[I], I = FParts.Count - 1));
    end;

    { how many there are is known at the end; a longer number may move a row, so until it holds }
    for var Attempt := 1 to 3 do
    begin
      var IsSettled := True;
      var Before := 0;
      for var I := 0 to FParts.Count - 1 do
      begin
        var Part := FParts[I];
        if Part.Asks and ((Part.Before <> Before) or (Part.OfAll <> Total)) then
        begin
          MakePart(Part, Fonts, Before, Total);
          IsSettled := False;
        end;
        Inc(Before, RoomOf(Part, I = FParts.Count - 1));
      end;
      Total := Before;
      if IsSettled then
        Break;
    end;

    FSaid.Clear;
    Result.Title := FTitle;
    if FCover <> nil then
    begin
      GiveContents;
      MakePart(FCover, Fonts, 0, Total);
    end;
    { what a file says of itself is the cover's, or the first report's }
    var First := if FCover <> nil then FCover else FParts[0];
    if Result.Title = '' then
      Result.Title := First.Title;
    { a cover's template is named for what it is, not for this document }
    if FCover <> nil then
      FCover.Title := Result.Title;
    Result.Author := First.Pages.Author;
    Result.Subject := First.Pages.Subject;
    Result.Keywords := First.Pages.Keywords;

    if FCover <> nil then
      Join(Result, FCover, False);
    for var I := 0 to FParts.Count - 1 do
      Join(Result, FParts[I], I = FParts.Count - 1);
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

{$REGION 'TReportBundleFile'}
function TReportBundleFile.ToText: string;
begin
  var Document := TXMLDocument.New;
  var Root := Document.DocumentNode.AppendChild('bundle');
  Root.SetAttr('xmlns', ReportBundleNamespace);
  Root.SetAttr('version', '1');
  if Title <> '' then
    Root.SetAttr('title', Title);
  if Cover <> '' then
    Root.SetAttr('cover', Cover);
  Root.SetAttr('numbering', NumberingNames[Numbering]);
  if NewSheet then
    Root.SetAttr('newSheet', 'true');
  for var Part in Parts do
  begin
    var Node := Root.AppendChild('report');
    Node.SetAttr('file', Part.FileName);
    if Part.Title <> '' then
      Node.SetAttr('title', Part.Title);
    if not Part.Enabled then
      Node.SetAttr('enabled', 'false');
  end;
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + #10 + Document.SaveToString([xsoIndent, xsoNoDecl]);
end;

procedure TReportBundleFile.LoadFromText(const AText: string);
begin
  Self := Default(TReportBundleFile);
  var Document := TXMLDocument.New;
  try
    Document.LoadFromString(AText);
  except
    on Error: EXmlError do
      raise EReportBundle.Create(SRes(@SBundleNotOne) + ': ' + Error.Message);
  end;
  var Root := Document.DocumentNode.Child('bundle');
  if not Root.IsAssigned then
    raise EReportBundle.Create(SRes(@SBundleNotOne));

  Title := Root.GetAttr('title');
  Cover := Root.GetAttr('cover');
  Numbering := if SameText(Root.GetAttr('numbering'), NumberingNames[bnThrough]) then bnThrough else bnEach;
  NewSheet := SameText(Root.GetAttr('newSheet'), 'true');
  var Node := Root.FirstChild;
  while Node.IsAssigned do
  begin
    if (Node.Kind = xnkElement) and SameText(Node.Name, 'report') then
    begin
      var Part: TReportBundlePart;
      Part.FileName := Node.GetAttr('file');
      Part.Title := Node.GetAttr('title');
      Part.Enabled := not SameText(Node.GetAttr('enabled', 'true'), 'false');
      Parts := Parts + [Part];
    end;
    Node := Node.NextSibling;
  end;
end;

procedure TReportBundleFile.LoadFromFile(const AFileName: string);

  function Whole(const AName: string): string;
  begin
    Result := if AName = '' then '' else ExpandFileName(TPath.Combine(ExtractFilePath(ExpandFileName(AFileName)), AName));
  end;

begin
  LoadFromText(TFile.ReadAllText(AFileName, TEncoding.UTF8));
  Cover := Whole(Cover);
  for var I := 0 to High(Parts) do
    Parts[I].FileName := Whole(Parts[I].FileName);
end;

procedure TReportBundleFile.SaveToFile(const AFileName: string);

  function Short(const AName: string): string;
  begin
    var Folder := ExtractFilePath(ExpandFileName(AFileName));
    Result := if (AName <> '') and SameText(Copy(AName, 1, Length(Folder)), Folder) then
      Copy(AName, Length(Folder) + 1, MaxInt) else AName;
  end;

begin
  var Written := Self;
  Written.Cover := Short(Cover);
  Written.Parts := Copy(Parts);
  for var I := 0 to High(Written.Parts) do
    Written.Parts[I].FileName := Short(Parts[I].FileName);
  TFile.WriteAllBytes(AFileName, TEncoding.UTF8.GetBytes(Written.ToText));
end;
{$ENDREGION}

var
  ReportingBundleResStrings: array[0..2] of TResStringItem;

initialization
  ReportingBundleResStrings[0].Res := @SBundleNotOne; ReportingBundleResStrings[0].Name := 'SBundleNotOne';
  ReportingBundleResStrings[1].Res := @SBundleEmpty; ReportingBundleResStrings[1].Name := 'SBundleEmpty';
  ReportingBundleResStrings[2].Res := @SBundleUntitled; ReportingBundleResStrings[2].Name := 'SBundleUntitled';
  RegisterLangStrings('Reporting.Bundle', ReportingBundleResStrings);

finalization
  UnregisterLangStrings(ReportingBundleResStrings);

end.
