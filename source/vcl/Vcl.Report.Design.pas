unit Vcl.Report.Design;

{ TReport's component editor, in the design package dclvclreport: the designer (a double click too) and the preview
  with the data the form has. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer;
{$ENDREGION}

type
  TReportComponentEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SysUtils,
  Vcl.MessageDialog,
  { a design host runs the scripts of the templates it previews }
  Reporting.Script,
  Vcl.Report,
  Vcl.ReportDesigner;
{$ENDREGION}

resourcestring
  SReportDesignVerb = '리포트 디자인(&D)...';
  SReportPreviewVerb = '미리보기(&P)...';

function TReportComponentEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TReportComponentEditor.GetVerb(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then SRes(@SReportDesignVerb) else SRes(@SReportPreviewVerb);
end;

function TReportComponentEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then 'report' else 'eye';
end;

procedure TReportComponentEditor.ExecuteVerb(AIndex: Integer);
begin
  var Report := Component as TReport;
  { in the designer the forms are in the project, not beside the IDE }
  var ProjectFolder := DesignBaseFolderOf(Report);
  if ProjectFolder <> '' then
    Report.FormFolder := ProjectFolder;
  try
    if AIndex = 1 then
      Report.Preview
    else if DesignReport(Report) and (Designer <> nil) then
      Designer.Modified;
  except
    { a database that is not there, a template half done: said, the form stays }
    on Error: Exception do
      TMessageDialog.Error(Error.Message);
  end;
end;

var
  ReportDesignResStrings: array[0..1] of TResStringItem;

initialization
  ReportDesignResStrings[0].Res := @SReportDesignVerb; ReportDesignResStrings[0].Name := 'SReportDesignVerb';
  ReportDesignResStrings[1].Res := @SReportPreviewVerb; ReportDesignResStrings[1].Name := 'SReportPreviewVerb';
  RegisterLangStrings('Vcl.Report.Design', ReportDesignResStrings);

finalization
  UnregisterLangStrings(ReportDesignResStrings);

end.
