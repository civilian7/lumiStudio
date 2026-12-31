/// <summary>TChart's design-time editor (the platform's SCChart.Design.Editors): Edit Chart... (its verb, a double click too)
///   opens the figure's JSON beside a live chart; OK writes it to FigureJson.</summary>
/// <remarks>
///   The JSON text, not the GUI form (TChartEditorForm): FigureJson is the single source, and the form edits the
///   Figure object, which TChartJson.ToJson does not write back whole (the layout's title and the like).
///   the platform's FigureJson property editor is not here: the inspector edits a TStrings as text itself.
/// </remarks>
unit Vcl.Chart.Design;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer;
{$ENDREGION}

type
  /// <summary>TChart's editor: one verb, Edit Chart..., a double click too.</summary>
  TChartComponentEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Splitter,
  Vcl.Memo,
  Vcl.DialogFooter,
  Vcl.Themes,
  Vcl.Chart;
{$ENDREGION}

resourcestring
  SEditChartVerb = '차트 편집(&C)...';
  SEditChartTitle = '차트 JSON 편집';

type
  /// <summary>The JSON on the left, the chart it draws on the right. A TForm, not a TDialog: it is sized (the
  ///   View grade, 1100 x 720), and a TDialog cannot be.</summary>
  TChartJsonDialog = class(TForm)
  private
    FMemo: TMemo;
    FPreview: TChart;
    procedure BuildControls;
    procedure MemoChange(ASender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    /// <summary>Edits AJson; True with the new text when OK closed it.</summary>
    class function Execute(var AJson: string): Boolean;
  end;

{$REGION 'TChartJsonDialog'}
constructor TChartJsonDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  { CreateNew leaves the form at 96 DPI (only the font follows the screen): scaled before the controls }
  ScaleForCurrentDPI;
  BuildControls;
end;

class function TChartJsonDialog.Execute(var AJson: string): Boolean;
begin
  var Dialog := TChartJsonDialog.CreateNew(nil);
  try
    Dialog.FMemo.Lines.Text := AJson;
    Dialog.FPreview.FigureJson := Dialog.FMemo.Lines;
    Result := Dialog.ShowModal = mrOk;
    if Result then
      AJson := Dialog.FMemo.Lines.Text;
  finally
    Dialog.Free;
  end;
end;

procedure TChartJsonDialog.BuildControls;
begin
  Caption := SEditChartTitle;
  Width := ScaleValue(1100);
  Height := ScaleValue(720);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;

  { the footer: OK and Cancel, their ModalResult, placed and scaled by it }
  TDialogFooter.Create(Self, [dbOK, dbCancel]).BtnOK.Default := True;

  var PreviewPanel := TPanel.Create(Self);
  PreviewPanel.Parent := Self;
  PreviewPanel.Align := alRight;
  PreviewPanel.Width := ScaleValue(540);

  FPreview := TChart.Create(Self);
  FPreview.Parent := PreviewPanel;
  FPreview.Align := alClient;
  FPreview.Interactive := False;

  var Splitter := TSplitter.Create(Self);
  Splitter.Parent := Self;
  Splitter.Align := alRight;

  { last: alClient takes what the others leave }
  FMemo := TMemo.Create(Self);
  FMemo.Parent := Self;
  FMemo.Align := alClient;
  FMemo.ScrollBars := System.UITypes.TScrollStyle.ssBoth;
  FMemo.WordWrap := False;
  { the theme's monospace families are a list (Cascadia Mono, Consolas): the first }
  FMemo.Font.Name := ThemeMetricStr('font.family.mono', 'Consolas').Split([','])[0].Trim;
  FMemo.OnChange := MemoChange;
end;

procedure TChartJsonDialog.MemoChange(ASender: TObject);
begin
  { the chart parses it: JSON it cannot read is an empty figure, not an exception }
  FPreview.FigureJson := FMemo.Lines;
end;
{$ENDREGION}

{$REGION 'TChartComponentEditor'}
function TChartComponentEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TChartComponentEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SEditChartVerb;
end;

function TChartComponentEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'chart';
end;

procedure TChartComponentEditor.ExecuteVerb(AIndex: Integer);
begin
  if AIndex <> 0 then
    Exit;

  var Chart := Component as TChart;
  var Json := Chart.FigureJson.Text;
  if TChartJsonDialog.Execute(Json) then
  begin
    Chart.FigureJson.Text := Json;
    if Designer <> nil then
      Designer.Modified;
  end;
end;
{$ENDREGION}

end.
