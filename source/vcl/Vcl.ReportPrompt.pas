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
    FFooter: TControl;
    { the editor of a kind, filled with what was given; not placed yet }
    function NewEditor(AKind: TReportDialogControlKind; AParameter: TReportParam; AData: TReportData;
      const AGiven: Variant; const ACaption: string): TControl;
    procedure AddRow(AParameter: TReportParam; AData: TReportData; const AGiven: Variant; var ATop: Integer);
    { the template's own dialog, as its designer laid it out }
    procedure FillDesigned(ADocument: TReportDocument; ALayout: TReportDialog; AData: TReportData;
      AValues: TDictionary<string, Variant>);
    procedure CloseAsked(ASender: TObject; var ACanClose: Boolean);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    destructor Destroy; override;
    { the rows; AValues: what the application or an earlier answer gave, by the lower-case name }
    { ALayout: which of the template's dialogs; nil: the first with controls, or rows made from the parameters }
    procedure Fill(ADocument: TReportDocument; AData: TReportData; AValues: TDictionary<string, Variant>;
      ALayout: TReportDialog = nil);
    function EditorOf(const AParameter: string): TControl;
    { what the editors hold. False: AProblem says which is empty or wrong, and AValues is as it was }
    function Read(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
  end;

{ True: the template asks nothing, or the reader answered and AValues has the answers. False: the reader closed the
  dialog }
function AskReportParameters(ADocument: TReportDocument; AData: TReportData; AValues: TDictionary<string, Variant>):
  Boolean;
function ReportAsksParameters(ADocument: TReportDocument): Boolean;
{ what a button of the dialog says: its caption, or its role's word in the reader's language }
function ReportDialogButtonCaption(AControl: TReportDialogControl): string;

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
  Vcl.Buttons,
  System.CommonStrings,
  Vcl.RadioGroup,
  Vcl.ListBox,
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

function ReportDialogButtonCaption(AControl: TReportDialogControl): string;
begin
  Result := if AControl.Caption <> '' then AControl.Caption else if AControl.Role = brCancel then SRes(@SCommonCancel)
    else SRes(@SCommonOK);
end;

function ReportAsksParameters(ADocument: TReportDocument): Boolean;
begin
  Result := Length(ADocument.AskedParameters) > 0;
end;

{ the editor a parameter has in the rows }
function RowKind(AParameter: TReportParam): TReportDialogControlKind;
begin
  case AParameter.Kind of
    pkCheck: Result := dkCheck;
    pkDate: Result := dkDate;
    pkChoice: Result := dkChoice;
  else
    Result := dkEdit;
  end;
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
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  OnCloseQuery := CloseAsked;
end;

destructor TReportPromptDialog.Destroy;
begin
  FChoiceValues.Free;
  FEditors.Free;
  FParameters.Free;
  inherited;
end;

function TReportPromptDialog.NewEditor(AKind: TReportDialogControlKind; AParameter: TReportParam; AData: TReportData;
  const AGiven: Variant; const ACaption: string): TControl;
begin
  var IsGiven := not VarIsNull(AGiven) and not VarIsEmpty(AGiven);

  case AKind of
    dkCheck:
      begin
        var Check := TCheckBox.Create(Self);
        Check.Caption := ACaption;
        Check.Checked := IsGiven and
          (VarIsStr(AGiven) and SameText(VarToStr(AGiven), 'true') or not VarIsStr(AGiven) and Boolean(AGiven));
        Result := Check;
      end;
    dkDate:
      begin
        var Picker := TDateTimePicker.Create(Self);
        Picker.AllowEmpty := not AParameter.Required;
        if VarIsType(AGiven, varDate) then
          Picker.Date := VarToDateTime(AGiven)
        else if AParameter.Required then
          Picker.Date := Date
        else
          Picker.Clear;
        Result := Picker;
      end;
    dkChoice:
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
          if IsGiven and (VarToStr(AGiven) = Values[I]) then
            Combo.ItemIndex := I;
        end;
        Result := Combo;
      end;
    dkRadio:
      begin
        var Group := TRadioGroup.Create(Self);
        Group.Caption := ACaption;
        var Values, Captions: TArray<string>;
        AParameter.ChoiceList(AData, Values, Captions);
        var Kept := TStringList.Create;
        FChoiceValues.Add(Group, Kept);
        for var I := 0 to High(Values) do
        begin
          Kept.Add(Values[I]);
          Group.Items.Add(Captions[I]);
          if IsGiven and (VarToStr(AGiven) = Values[I]) then
            Group.ItemIndex := I;
        end;
        Result := Group;
      end;
    dkList:
      begin
        var List := TListBox.Create(Self);
        var Values, Captions: TArray<string>;
        AParameter.ChoiceList(AData, Values, Captions);
        var Kept := TStringList.Create;
        FChoiceValues.Add(List, Kept);
        for var I := 0 to High(Values) do
        begin
          Kept.Add(Values[I]);
          List.Add(Captions[I]);
          if IsGiven and (VarToStr(AGiven) = Values[I]) then
            List.SelectedIndex := I;
        end;
        Result := List;
      end;
  else
    var Edit := TEdit.Create(Self);
    if IsGiven then
      Edit.Text := if VarIsType(AGiven, varDate) then FormatDateTime('yyyy"-"mm"-"dd', VarToDateTime(AGiven)) else
        VarToStr(AGiven);
    Result := Edit;
  end;

  Result.Name := 'Editor' + IntToStr(FEditors.Count);
  FParameters.Add(AParameter);
  FEditors.Add(Result);
end;

procedure TReportPromptDialog.AddRow(AParameter: TReportParam; AData: TReportData; const AGiven: Variant;
  var ATop: Integer);
begin
  var EditorLeft := ScaleValue(Margin + LabelWidth);
  var EditorWidth := ClientWidth - EditorLeft - ScaleValue(Margin);
  var Editor := NewEditor(RowKind(AParameter), AParameter, AData, AGiven, CaptionOf(AParameter));

  if AParameter.Kind <> pkCheck then
  begin
    var Title := TLabel.Create(Self);
    Title.Parent := Self;
    Title.AutoSize := False;
    Title.Caption := CaptionOf(AParameter);
    Title.SetBounds(ScaleValue(Margin), ATop, ScaleValue(LabelWidth), ScaleValue(RowHeight));
  end;
  Editor.Parent := Self;
  Editor.SetBounds(EditorLeft, ATop, EditorWidth, ScaleValue(RowHeight));
  if Editor is TWinControl then
    TWinControl(Editor).TabOrder := FEditors.Count - 1;
  Inc(ATop, ScaleValue(RowHeight + RowGap));
end;

procedure TReportPromptDialog.FillDesigned(ADocument: TReportDocument; ALayout: TReportDialog; AData: TReportData;
  AValues: TDictionary<string, Variant>);
begin
  var Layout := ALayout;
  if Layout.Caption <> '' then
    Caption := Layout.Caption;
  ClientWidth := ScaleValue(Layout.Width);
  if Layout.HasButtons then
  begin
    { its own buttons end it: nothing is added under the controls }
    FreeAndNil(FFooter);
    ClientHeight := ScaleValue(Layout.Height);
  end
  else
    ClientHeight := ScaleValue(Layout.Height) + ScaleValue(FooterRoom - Margin);

  var HasDefault := False;
  { the frames first: what stands in them is drawn over them }
  for var Pass := 0 to 1 do
    for var Control in Layout.Controls do
    begin
      if (Control.Kind = dkGroup) <> (Pass = 0) then
        Continue;

      var Placed: TControl := nil;
      case Control.Kind of
        dkGroup:
          begin
            var Frame := TGroupBox.Create(Self);
            Frame.Caption := Control.Caption;
            Placed := Frame;
          end;
        dkLabel:
          begin
            var Title := TLabel.Create(Self);
            Title.AutoSize := False;
            Title.Caption := Control.Caption;
            Placed := Title;
          end;
        dkButton:
          begin
            var Button := TButton.Create(Self);
            Button.Caption := ReportDialogButtonCaption(Control);
            Button.ModalResult := if Control.Role = brCancel then mrCancel else mrOk;
            Button.Cancel := Control.Role = brCancel;
            if (Control.Role = brOk) and not HasDefault then
            begin
              Button.Default := True;
              HasDefault := True;
            end;
            Button.Name := 'Button' + Control.Name;
            Placed := Button;
          end;
      else
        var Parameter := ADocument.FindParameter(Control.Parameter);
        { one editor a parameter: a second control of it, or one of no parameter, is left out }
        if (Parameter = nil) or (FParameters.IndexOf(Parameter) >= 0) then
          Continue;
        var Given: Variant;
        if (AValues = nil) or not AValues.TryGetValue(LowerCase(Parameter.Name), Given) then
          Given := ReportParameterValue(Parameter.Value);
        Placed := NewEditor(Control.Kind, Parameter, AData, Given,
          if Control.Caption <> '' then Control.Caption else CaptionOf(Parameter));
      end;

      Placed.Parent := Self;
      Placed.SetBounds(ScaleValue(Control.Left), ScaleValue(Control.Top), ScaleValue(Control.Width),
        ScaleValue(Control.Height));
      if (Placed is TWinControl) and not (Control.Kind in [dkGroup, dkButton]) then
        TWinControl(Placed).TabOrder := FEditors.Count - 1;
    end;

  if (FEditors.Count > 0) and (FEditors[0] is TWinControl) then
    ActiveControl := TWinControl(FEditors[0]);
end;

procedure TReportPromptDialog.Fill(ADocument: TReportDocument; AData: TReportData;
  AValues: TDictionary<string, Variant>; ALayout: TReportDialog);
begin
  var Designed := ADocument.DesignedDialogs;
  if (ALayout = nil) and (Length(Designed) > 0) then
    ALayout := Designed[0];
  if ALayout <> nil then
  begin
    FillDesigned(ADocument, ALayout, AData, AValues);
    Exit;
  end;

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

    { by the editor: a designed dialog may ask a parameter in another way than its kind's }
    if Editor is TCheckBox then
      Answer := TCheckBox(Editor).Checked
    else if Editor is TDateTimePicker then
    begin
      if not TDateTimePicker(Editor).IsEmpty then
        Answer := VarFromDateTime(TDateTimePicker(Editor).Date);
    end
    else if Editor is TComboBox then
    begin
      if TComboBox(Editor).ItemIndex >= 0 then
        Answer := ReportParameterValue(FChoiceValues[Editor][TComboBox(Editor).ItemIndex]);
    end
    else if Editor is TRadioGroup then
    begin
      if TRadioGroup(Editor).ItemIndex >= 0 then
        Answer := ReportParameterValue(FChoiceValues[Editor][TRadioGroup(Editor).ItemIndex]);
    end
    else if Editor is TListBox then
    begin
      if TListBox(Editor).SelectedIndex >= 0 then
        Answer := ReportParameterValue(FChoiceValues[Editor][TListBox(Editor).SelectedIndex]);
    end
    else if Parameter.Kind = pkNumber then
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
    end
    else if TEdit(Editor).Text <> '' then
      { a text stays a text; a date or a check typed into an edit is read as the template's own values are }
      Answer := if Parameter.Kind = pkText then Variant(TEdit(Editor).Text) else
        ReportParameterValue(TEdit(Editor).Text);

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

  { the template's dialogs one after another, each with the answers of those before it; without one, a dialog made
    from the parameters. Closing any of them gives the report up }
  var Layouts: TArray<TReportDialog> := ADocument.DesignedDialogs;
  if Length(Layouts) = 0 then
    Layouts := [nil];
  Result := True;
  for var Layout in Layouts do
  begin
    var Dialog := TReportPromptDialog.CreateNew(nil);
    try
      Dialog.Fill(ADocument, AData, AValues, Layout);
      Result := Dialog.ShowModal = mrOk;
      var Problem: string;
      if Result then
        Result := Dialog.Read(AValues, Problem);
    finally
      Dialog.Free;
    end;
    if not Result then
      Break;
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
