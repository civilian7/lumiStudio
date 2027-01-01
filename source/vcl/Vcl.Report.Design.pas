unit Vcl.Report.Design;

{ TReport's component editor, in the design package dclvclreport. A template is made in the designer, a program of its
  own (lumiReport); here it is imported into the form with the datasets it names, and previewed with the data the form
  has. A table no dataset gives shows the template's sample rows. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer,
  Vcl.Report;
{$ENDREGION}

type
  TReportComponentEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
    { a report without a template imports one, else previews }
    procedure Edit; override;
    { Reporting.Script for a template with a script, Reporting.Sources for one with queries of its own }
    procedure RequiresUnits(AUnits: TStrings); override;
  end;

{ Reads AFileName into AReport.Template and adds a DataSets item for each table its bands name and no query of its own
  gives, bound to the component of that name on the report's owner. ANotes gets a line for each thing left to do.
  Raises what loading the template raises; AReport is unchanged then }
procedure ImportReportTemplate(AReport: TReport; const AFileName: string; ANotes: TStrings);

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SysUtils,
  System.TypInfo,
  System.IOUtils,
  Data.DB,
  Vcl.Dialogs,
  Vcl.MessageDialog,
  { a design host runs the scripts and the queries of the templates it previews }
  Reporting.Script,
  Reporting.Sources,
  Reporting.Data,
  Reporting.Model,
  Reporting.Pages,
  Reporting.Engine;
{$ENDREGION}

resourcestring
  SReportPreviewVerb = '미리보기(&P)...';
  SReportImportVerb = '템플릿 가져오기(&I)...';
  SReportTemplateFilter = '리포트 템플릿 (*.lumireport)|*.lumireport|모든 파일 (*.*)|*.*';
  SReportImportDone = '템플릿을 가져왔습니다.';
  SReportNoDataSet = '%s: 같은 이름의 데이터셋이 없습니다. DataSets 에서 정하세요.';
  SReportSampleShown = '%s: 같은 이름의 데이터셋이 없습니다. 미리보기는 샘플 데이터를 씁니다.';
  SReportFileBeside = '%s: 템플릿이 읽는 파일입니다. 프로그램을 배포할 때 실행 파일 폴더에 두세요.';

{ "orders.items" is "orders"'s; a query of the template's own gives its table itself }
procedure TakeTable(ADocument: TReportDocument; ATables: TStringList; const ATable: string);
begin
  var Name := Trim(ATable);
  if Pos('.', Name) > 0 then
    Name := Copy(Name, 1, Pos('.', Name) - 1);
  if (Name <> '') and (ADocument.FindQuery(Name) = nil) and (ATables.IndexOf(Name) < 0) then
    ATables.Add(Name);
end;

{ the names the bands and what is in them read rows by, each once, and the files the items name }
procedure TablesOf(ADocument: TReportDocument; ATables, AFiles: TStringList);
begin
  ADocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      TakeTable(ADocument, ATables, ABand.Table);
      for var Item in ABand.Items do
      begin
        if IsPublishedProp(Item, 'Table') then
          TakeTable(ADocument, ATables, GetStrProp(Item, 'Table'));
        if (Item is TReportImageItem) and (TReportImageItem(Item).FileName <> '') then
          AFiles.Add(TReportImageItem(Item).FileName)
        else if (Item is TReportFormItem) and (TReportFormItem(Item).Source <> '') then
          AFiles.Add(TReportFormItem(Item).Source);
      end;
    end);
  for var Parameter in ADocument.Parameters do
    TakeTable(ADocument, ATables, Parameter.Table);
end;

function ItemOf(AReport: TReport; const ATable: string): TReportDataSetItem;
begin
  for var I := 0 to AReport.DataSets.Count - 1 do
    if SameText(AReport.DataSets[I].EffectiveName, ATable) then
      Exit(AReport.DataSets[I]);
  Result := nil;
end;

procedure ImportReportTemplate(AReport: TReport; const AFileName: string; ANotes: TStrings);
begin
  var Document := TReportDocument.Create;
  var Tables := TStringList.Create;
  var Files := TStringList.Create;
  try
    Tables.CaseSensitive := False;
    Document.LoadFromFile(AFileName);
    TablesOf(Document, Tables, Files);

    AReport.Template.Text := Document.ToText;
    AReport.FileName := '';

    for var Table in Tables do
    begin
      var Item := ItemOf(AReport, Table);
      if Item = nil then
      begin
        Item := AReport.DataSets.Add;
        Item.TableName := Table;
      end;
      if (Item.DataSet = nil) and (AReport.Owner <> nil) then
      begin
        var Found := AReport.Owner.FindComponent(Table);
        if Found is TDataSet then
          Item.DataSet := TDataSet(Found);
      end;
      if Item.DataSet <> nil then
        Continue;
      if (Document.SampleData <> nil) and Document.SampleData.Contains(Table) then
        ANotes.Add(Format(SRes(@SReportSampleShown), [Table]))
      else
        ANotes.Add(Format(SRes(@SReportNoDataSet), [Table]));
    end;
    for var Source in Files do
      ANotes.Add(Format(SRes(@SReportFileBeside), [Source]));
  finally
    Files.Free;
    Tables.Free;
    Document.Free;
  end;
end;

{ the preview as the program will show it, the template's sample rows where the form gives none }
procedure PreviewWithSample(AReport: TReport);
begin
  if not AReport.AskParameters then
    Exit;
  var Pages: TReportPages := nil;
  var Engine: TReportEngine := nil;
  var Run := TReportRun.Create(AReport, nil, True);
  try
    Engine := Run.NewEngine;
    Pages := Engine.Run;
  finally
    Engine.Free;
    Run.Free;
  end;
  try
    PreviewReportPages(Pages, AReport.InkLevel, AReport.BarcodeTrim);
  finally
    Pages.Free;
  end;
end;

{ DesignReportTool. The template's queries are not run: checking a file opens no database }
function CheckReportFile(const AFileName, APicturesFolder: string; AFindings: TStrings): Boolean;
begin
  var Document := TReportDocument.Create;
  var Issues := TReportIssues.Create;
  var Data := TReportData.Create;
  try
    try
      Document.LoadFromFile(AFileName, Issues);
      if Document.SampleData <> nil then
        Data.AddJson(Document.SampleData);
      if not Issues.HasErrors then
        Document.Validate(Issues, if (Document.SampleData <> nil) and (Document.Queries.Count = 0) then Data else nil);
      for var Issue in Issues do
        AFindings.Add((if Issue.IsWarning then 'warning: ' else 'error: ') + Issue.ToString);
      Result := not Issues.HasErrors;
      if not Result or (APicturesFolder = '') then
        Exit;

      if Document.Queries.Count > 0 then
        AFindings.Add('warning: queries: not run here; their tables have the rows of sampleData only');
      var Pages: TReportPages := nil;
      var Engine := TReportEngine.Create(Document, Data);
      try
        Pages := Engine.Run;
        var Base := IncludeTrailingPathDelimiter(APicturesFolder) + ChangeFileExt(ExtractFileName(AFileName), '');
        for var Index := 0 to Pages.Count - 1 do
        begin
          var PageFile := Format('%s-%.3d.png', [Base, Index + 1]);
          TFile.WriteAllBytes(PageFile, ReportPagePng(Pages, Index, 96));
          AFindings.Add('page: ' + PageFile);
        end;
      finally
        Pages.Free;
        Engine.Free;
      end;
    except
      on Error: Exception do
      begin
        AFindings.Add('error: ' + ExtractFileName(AFileName) + ': ' + Error.Message);
        Result := False;
      end;
    end;
  finally
    Data.Free;
    Issues.Free;
    Document.Free;
  end;
end;

function TReportComponentEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TReportComponentEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(if AIndex = 0 then @SReportPreviewVerb else @SReportImportVerb);
end;

function TReportComponentEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then 'eye' else 'folder-open';
end;

procedure TReportComponentEditor.Edit;
begin
  var Report := Component as TReport;
  ExecuteVerb(if (Trim(Report.Template.Text) = '') and (Report.FileName = '') then 1 else 0);
end;

procedure TReportComponentEditor.ExecuteVerb(AIndex: Integer);
begin
  var Report := Component as TReport;
  { at design time the forms are in the project, not beside the IDE }
  var ProjectFolder := DesignBaseFolderOf(Report);
  if ProjectFolder <> '' then
    Report.FormFolder := ProjectFolder;
  try
    if AIndex = 0 then
      PreviewWithSample(Report)
    else
    begin
      var Dialog := TOpenDialog.Create(nil);
      var Notes := TStringList.Create;
      try
        Dialog.Filter := SRes(@SReportTemplateFilter);
        Dialog.InitialDir := ProjectFolder;
        if not Dialog.Execute then
          Exit;
        ImportReportTemplate(Report, Dialog.FileName, Notes);
        if Designer <> nil then
          Designer.Modified;
        Notes.Insert(0, SRes(@SReportImportDone));
        TMessageDialog.Info(Trim(Notes.Text));
      finally
        Notes.Free;
        Dialog.Free;
      end;
    end;
  except
    { a database that is not there, a template half done: said, the form stays }
    on Error: Exception do
      TMessageDialog.Error(Error.Message);
  end;
end;

procedure TReportComponentEditor.RequiresUnits(AUnits: TStrings);
begin
  var Report := Component as TReport;
  if Trim(Report.Template.Text) = '' then
    Exit;
  try
    var Document := Report.CreateDocument;
    try
      if Trim(Document.Script.Text) <> '' then
        AUnits.Add('Reporting.Script');
      if Document.Queries.Count > 0 then
        AUnits.Add('Reporting.Sources');
    finally
      Document.Free;
    end;
  except
    { a template that does not load asks for nothing; the preview says why }
    on Exception do ;
  end;
end;

var
  ReportDesignResStrings: array[0..6] of TResStringItem;

initialization
  ReportDesignResStrings[0].Res := @SReportPreviewVerb; ReportDesignResStrings[0].Name := 'SReportPreviewVerb';
  ReportDesignResStrings[1].Res := @SReportImportVerb; ReportDesignResStrings[1].Name := 'SReportImportVerb';
  ReportDesignResStrings[2].Res := @SReportTemplateFilter; ReportDesignResStrings[2].Name := 'SReportTemplateFilter';
  ReportDesignResStrings[3].Res := @SReportImportDone; ReportDesignResStrings[3].Name := 'SReportImportDone';
  ReportDesignResStrings[4].Res := @SReportNoDataSet; ReportDesignResStrings[4].Name := 'SReportNoDataSet';
  ReportDesignResStrings[5].Res := @SReportSampleShown; ReportDesignResStrings[5].Name := 'SReportSampleShown';
  ReportDesignResStrings[6].Res := @SReportFileBeside; ReportDesignResStrings[6].Name := 'SReportFileBeside';
  RegisterLangStrings('Vcl.Report.Design', ReportDesignResStrings);
  DesignReportTool := CheckReportFile;

finalization
  DesignReportTool := nil;
  UnregisterLangStrings(ReportDesignResStrings);

end.
