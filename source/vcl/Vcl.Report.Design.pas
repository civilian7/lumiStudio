unit Vcl.Report.Design;

{ TReport's component editor, in the design package dclvclreport: the preview (a double click too) with the data the
  form has. A template is made in the designer, a program of its own (lumiReport); here it is loaded and run. }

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
  Vcl.Report;
{$ENDREGION}

resourcestring
  SReportPreviewVerb = '미리보기(&P)...';

function TReportComponentEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TReportComponentEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SReportPreviewVerb);
end;

function TReportComponentEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'eye';
end;

procedure TReportComponentEditor.ExecuteVerb(AIndex: Integer);
begin
  var Report := Component as TReport;
  { at design time the forms are in the project, not beside the IDE }
  var ProjectFolder := DesignBaseFolderOf(Report);
  if ProjectFolder <> '' then
    Report.FormFolder := ProjectFolder;
  try
    Report.Preview;
  except
    { a database that is not there, a template half done: said, the form stays }
    on Error: Exception do
      TMessageDialog.Error(Error.Message);
  end;
end;

var
  ReportDesignResStrings: array[0..0] of TResStringItem;

initialization
  ReportDesignResStrings[0].Res := @SReportPreviewVerb; ReportDesignResStrings[0].Name := 'SReportPreviewVerb';
  RegisterLangStrings('Vcl.Report.Design', ReportDesignResStrings);

finalization
  UnregisterLangStrings(ReportDesignResStrings);

end.
