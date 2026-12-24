unit Vcl.ReportPrompt;

{ The dialog that asks a report's parameters of the reader before it is shown or printed: a row for each parameter of
  the template with "prompt", an editor after its kind (text, number, date, check, choice). TReport.AskParameters
  shows it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.Controls,
  Vcl.Forms,
  Reporting.Data,
  Reporting.Model;
{$ENDREGION}

type
  TReportPromptDialog = class(TForm)
  private
    FParameters: TList<TReportParam>;
    FEditors: TList<TControl>;
    { of a choice's editor, by its place in the list }
    FChoiceValues: TObjectDictionary<TControl, TStringList>;
    procedure AddRow(AParameter: TReportParam; AData: TReportData; const AGiven: Variant; var ATop: Integer);
    procedure CloseAsked(ASender: TObject; var ACanClose: Boolean);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    destructor Destroy; override;
    { the rows; AValues: what the application or an earlier answer gave, by the lower-case name }
    procedure Fill(ADocument: TReportDocument; AData: TReportData; AValues: TDictionary<string, Variant>);
    function EditorOf(const AParameter: string): TControl;
    { what the editors hold. False: AProblem says which is empty or wrong, and AValues is as it was }
    function Read(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
  end;

{ True: the template asks nothing, or the reader answered and AValues has the answers. False: the reader closed the
  dialog }
function AskReportParameters(ADocument: TReportDocument; AData: TReportData; AValues: TDictionary<string, Variant>):
  Boolean;
function ReportAsksParameters(ADocument: TReportDocument): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.Math,
  System.UITypes,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.DateTimePicker,
  Vcl.DialogFooter,
  Vcl.MessageDialog;
{$ENDREGION}

resourcestring
  SPromptCaption = '리포트 조건';
  SPromptRequired = '값을 넣어야 합니다: %s';
  SPromptNotNumber = '숫자가 아닙니다: %s';

const
  { at 96 dots an inch }
  DialogWidth = 400;
  Margin = 16;
  LabelWidth = 120;
  RowHeight = 28;
  RowGap = 8;
  FooterRoom = 80;

function CaptionOf(AParameter: TReportParam): string;
begin
  Result := if AParameter.Caption <> '' then AParameter.Caption else AParameter.Name;
end;

function ReportAsksParameters(ADocument: TReportDocument): Boolean;
begin
  Result := False;
  for var Parameter in ADocument.Parameters do
    Result := Result or Parameter.Prompt;
end;

constructor TReportPromptDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  FParameters := TList<TReportParam>.Create;
  FEditors := TList<TControl>.Create;
  FChoiceValues := TObjectDictionary<TControl, TStringList>.Create([doOwnsValues]);
  ScaleForCurrentDPI;
  Caption := SRes(@SPromptCaption);
  Width := ScaleValue(DialogWidth);
  Position := poScreenCenter;
  BorderStyle := bsDialog;
  TDialogFooter.Create(Self, [dbOK, dbCancel]);
  OnCloseQuery := CloseAsked;
end;

destructor TReportPromptDialog.Destroy;
begin
  FChoiceValues.Free;
  FEditors.Free;
  FParameters.Free;
  inherited;
end;

procedure TReportPromptDialog.AddRow(AParameter: TReportParam; AData: TReportData; const AGiven: Variant;
  var ATop: Integer);
begin
  var EditorLeft := ScaleValue(Margin + LabelWidth);
  var EditorWidth := ClientWidth - EditorLeft - ScaleValue(Margin);
  var Editor: TControl;

  case AParameter.Kind of
    pkCheck:
      begin
        var Check := TCheckBox.Create(Self);
        Check.Caption := CaptionOf(AParameter);
        Check.Checked := not VarIsNull(AGiven) and not VarIsEmpty(AGiven) and
          (VarIsStr(AGiven) and SameText(VarToStr(AGiven), 'true') or not VarIsStr(AGiven) and Boolean(AGiven));
        Editor := Check;
      end;
    pkDate:
      begin
        var Picker := TDateTimePicker.Create(Self);
        Picker.AllowEmpty := not AParameter.Required;
        if VarIsType(AGiven, varDate) then
          Picker.Date := VarToDateTime(AGiven)
        else if AParameter.Required then
          Picker.Date := Date
        else
          Picker.Clear;
        Editor := Picker;
      end;
    pkChoice:
      begin
        var Combo := TComboBox.Create(Self);
        var Values, Captions: TArray<string>;
        AParameter.ChoiceList(AData, Values, Captions);
        var Kept := TStringList.Create;
        FChoiceValues.Add(Combo, Kept);
        for var I := 0 to High(Values) do
        begin
          Kept.Add(Values[I]);
          Combo.Items.Add(Captions[I]);
          if not VarIsNull(AGiven) and (VarToStr(AGiven) = Values[I]) then
            Combo.ItemIndex := I;
        end;
        Editor := Combo;
      end;
  else
    var Edit := TEdit.Create(Self);
    if not VarIsNull(AGiven) and not VarIsEmpty(AGiven) then
      Edit.Text := VarToStr(AGiven);
    Editor := Edit;
  end;

  if AParameter.Kind <> pkCheck then
  begin
    var Title := TLabel.Create(Self);
    Title.Parent := Self;
    Title.AutoSize := False;
    Title.Caption := CaptionOf(AParameter);
    Title.SetBounds(ScaleValue(Margin), ATop, ScaleValue(LabelWidth), ScaleValue(RowHeight));
  end;
  Editor.Parent := Self;
  Editor.Name := 'Editor' + IntToStr(FEditors.Count);
  Editor.SetBounds(EditorLeft, ATop, EditorWidth, ScaleValue(RowHeight));
  if Editor is TWinControl then
    TWinControl(Editor).TabOrder := FEditors.Count;

  FParameters.Add(AParameter);
  FEditors.Add(Editor);
  Inc(ATop, ScaleValue(RowHeight + RowGap));
end;

procedure TReportPromptDialog.Fill(ADocument: TReportDocument; AData: TReportData;
  AValues: TDictionary<string, Variant>);
begin
  var Top := ScaleValue(Margin);
  for var Parameter in ADocument.Parameters do
  begin
    if not Parameter.Prompt then
      Continue;
    var Given: Variant;
    if (AValues = nil) or not AValues.TryGetValue(LowerCase(Parameter.Name), Given) then
      Given := ReportParameterValue(Parameter.Value);
    AddRow(Parameter, AData, Given, Top);
  end;
  ClientHeight := Top + ScaleValue(FooterRoom - RowGap);
  if (FEditors.Count > 0) and (FEditors[0] is TWinControl) then
    ActiveControl := TWinControl(FEditors[0]);
end;

function TReportPromptDialog.EditorOf(const AParameter: string): TControl;
begin
  for var I := 0 to FParameters.Count - 1 do
    if SameText(FParameters[I].Name, AParameter) then
      Exit(FEditors[I]);
  Result := nil;
end;

function TReportPromptDialog.Read(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
begin
  AProblem := '';
  var Answers: TArray<Variant>;
  SetLength(Answers, FParameters.Count);

  for var I := 0 to FParameters.Count - 1 do
  begin
    var Parameter := FParameters[I];
    var Editor := FEditors[I];
    var Answer: Variant := Null;

    case Parameter.Kind of
      pkCheck:
        Answer := TCheckBox(Editor).Checked;
      pkDate:
        if not TDateTimePicker(Editor).IsEmpty then
          Answer := VarFromDateTime(TDateTimePicker(Editor).Date);
      pkChoice:
        if TComboBox(Editor).ItemIndex >= 0 then
          Answer := ReportParameterValue(FChoiceValues[Editor][TComboBox(Editor).ItemIndex]);
      pkNumber:
        begin
          var Text := Trim(TEdit(Editor).Text);
          var Number: Double;
          if Text <> '' then
          begin
            if not TryStrToFloat(Text, Number) and not TryStrToFloat(Text, Number, TFormatSettings.Invariant) then
            begin
              AProblem := SRes(@SPromptNotNumber, [CaptionOf(Parameter)]);
              Exit(False);
            end;
            Answer := if Frac(Number) = 0 then Variant(Trunc(Number)) else Variant(Number);
          end;
        end;
    else
      if TEdit(Editor).Text <> '' then
        Answer := TEdit(Editor).Text;
    end;

    if Parameter.Required and VarIsNull(Answer) then
    begin
      AProblem := SRes(@SPromptRequired, [CaptionOf(Parameter)]);
      Exit(False);
    end;
    Answers[I] := Answer;
  end;

  for var I := 0 to FParameters.Count - 1 do
    AValues.AddOrSetValue(LowerCase(FParameters[I].Name), Answers[I]);
  Result := True;
end;

procedure TReportPromptDialog.CloseAsked(ASender: TObject; var ACanClose: Boolean);
begin
  if ModalResult <> mrOk then
    Exit;
  var Checked := TDictionary<string, Variant>.Create;
  try
    var Problem: string;
    ACanClose := Read(Checked, Problem);
    if not ACanClose then
      TMessageDialog.Error(Problem);
  finally
    Checked.Free;
  end;
end;

function AskReportParameters(ADocument: TReportDocument; AData: TReportData; AValues: TDictionary<string, Variant>):
  Boolean;
begin
  if not ReportAsksParameters(ADocument) then
    Exit(True);

  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Dialog.Fill(ADocument, AData, AValues);
    Result := Dialog.ShowModal = mrOk;
    var Problem: string;
    if Result then
      Result := Dialog.Read(AValues, Problem);
  finally
    Dialog.Free;
  end;
end;

var
  ReportPromptResStrings: array[0..2] of TResStringItem;

initialization
  ReportPromptResStrings[0].Res := @SPromptCaption; ReportPromptResStrings[0].Name := 'SPromptCaption';
  ReportPromptResStrings[1].Res := @SPromptRequired; ReportPromptResStrings[1].Name := 'SPromptRequired';
  ReportPromptResStrings[2].Res := @SPromptNotNumber; ReportPromptResStrings[2].Name := 'SPromptNotNumber';
  RegisterLangStrings('Vcl.ReportPrompt', ReportPromptResStrings);

finalization
  UnregisterLangStrings(ReportPromptResStrings);

end.
