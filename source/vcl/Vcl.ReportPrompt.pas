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
  Vcl.Panel,
  Vcl.Forms,
  Reporting.Data,
  Reporting.Model,
  Reporting.Engine;
{$ENDREGION}

type
  TReportPromptDialog = class(TForm)
  private
    FParameters: TList<TReportParam>;
    FEditors: TList<TControl>;
    { of a choice's editor, by its place in the list }
    FChoiceValues: TObjectDictionary<TControl, TStringList>;
    FFooter: TControl;
    FDocument: TReportDocument;
    FLayout: TReportDialog;
    FScript: TReportScript;
    { what the application or an earlier dialog answered }
    FGiven: TDictionary<string, Variant>;
    FHandlers: TDictionary<TObject, string>;
    FSenders: TDictionary<TObject, string>;
    FFiring: Boolean;
    FRefused: Boolean;
    function EditorAnswer(AIndex: Integer; out AProblem: string): Variant;
    procedure SetEditor(AIndex: Integer; const AValue: Variant);
    function Refuses(const AAnswer: Variant; out AProblem: string): Boolean;
    procedure Tell(const AProblem: string);
    procedure Watch(AControl: TControl; AModel: TReportDialogControl);
    procedure EditorChanged(ASender: TObject);
    procedure ListChanged(ASender: TObject; AIndex: Integer);
    procedure ButtonClicked(ASender: TObject);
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
    { a function of the template's script, as an event of the dialog calls it (see TReportDialogControl.OnChange) }
    function FireEvent(const AHandler, ASender: string): Variant;
    { OK: the answers are read and the dialog's OnAccept asked. False: AProblem, '' when the function only said no }
    function Accept(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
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
  SPromptNoHandler = '스크립트에 %s 함수가 없습니다';
  SPromptNoRows = '대화상자에서는 %s을(를) 쓸 수 없습니다. 매개변수는 params로 읽으십시오';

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
  FGiven := TDictionary<string, Variant>.Create;
  FParameters := TList<TReportParam>.Create;
  FEditors := TList<TControl>.Create;
  FChoiceValues := TObjectDictionary<TControl, TStringList>.Create([doOwnsValues]);
  FHandlers := TDictionary<TObject, string>.Create;
  FSenders := TDictionary<TObject, string>.Create;
  ScaleForCurrentDPI;
  Caption := SRes(@SPromptCaption);
  Width := ScaleValue(DialogWidth);
  Position := poScreenCenter;
  BorderStyle := bsDialog;
  var Footer := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter := Footer;
  { values to fill in, not a question: Enter is OK (a footer's own default is the button that refuses) }
  Footer.BtnCancel.Default := False;
  Footer.BtnOK.Default := True;
  OnCloseQuery := CloseAsked;
end;

destructor TReportPromptDialog.Destroy;
begin
  FScript.Free;
  FGiven.Free;
  FSenders.Free;
  FHandlers.Free;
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
  FLayout := ALayout;
  if Layout.Caption <> '' then
    Caption := Layout.Caption;
  ClientWidth := ScaleValue(Layout.Width);
  if Layout.HasButtons then
  begin
    { its own buttons end it: nothing is added under the controls }
    FreeAndNil(FFooter);
    ClientHeight := ScaleValue(Layout.Height);
    if Layout.FooterTop < Layout.Height then
    begin
      { under them the strip the given ones stand on }
      var Strip := TPanel.Create(Self);
      Strip.Parent := Self;
      Strip.Align := alBottom;
      Strip.BorderEdges := [beTop];
      Strip.Height := ScaleValue(Layout.Height) - ScaleValue(Layout.FooterTop);
      FFooter := Strip;
    end;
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

      Watch(Placed, Control);
      Placed.Parent := Self;
      Placed.SetBounds(ScaleValue(Control.Left), ScaleValue(Control.Top), ScaleValue(Control.Width),
        ScaleValue(Control.Height));
      if (Placed is TWinControl) and not (Control.Kind in [dkGroup, dkButton]) then
        TWinControl(Placed).TabOrder := FEditors.Count - 1;
    end;

  if (FEditors.Count > 0) and (FEditors[0] is TWinControl) then
    ActiveControl := TWinControl(FEditors[0]);
  FireEvent(Layout.OnShow, Layout.Name);
end;

procedure TReportPromptDialog.Fill(ADocument: TReportDocument; AData: TReportData;
  AValues: TDictionary<string, Variant>; ALayout: TReportDialog);
begin
  FDocument := ADocument;
  FGiven.Clear;
  if AValues <> nil then
    for var Pair in AValues do
      FGiven.Add(Pair.Key, Pair.Value);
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

{ what an editor holds; AProblem: it holds what cannot be read }
function TReportPromptDialog.EditorAnswer(AIndex: Integer; out AProblem: string): Variant;
begin
  AProblem := '';
  Result := Null;
  var I := AIndex;
  var Parameter := FParameters[I];
  var Editor := FEditors[I];

  { by the editor: a designed dialog may ask a parameter in another way than its kind's }
  if Editor is TCheckBox then
    Result := TCheckBox(Editor).Checked
  else if Editor is TDateTimePicker then
  begin
    if not TDateTimePicker(Editor).IsEmpty then
      Result := VarFromDateTime(TDateTimePicker(Editor).Date);
  end
  else if Editor is TComboBox then
  begin
    if TComboBox(Editor).ItemIndex >= 0 then
      Result := ReportParameterValue(FChoiceValues[Editor][TComboBox(Editor).ItemIndex]);
  end
  else if Editor is TRadioGroup then
  begin
    if TRadioGroup(Editor).ItemIndex >= 0 then
      Result := ReportParameterValue(FChoiceValues[Editor][TRadioGroup(Editor).ItemIndex]);
  end
  else if Editor is TListBox then
  begin
    if TListBox(Editor).SelectedIndex >= 0 then
      Result := ReportParameterValue(FChoiceValues[Editor][TListBox(Editor).SelectedIndex]);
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
        Exit(Null);
      end;
      Result := if Frac(Number) = 0 then Variant(Trunc(Number)) else Variant(Number);
    end;
  end
  else if TEdit(Editor).Text <> '' then
    { a text stays a text; a date or a check typed into an edit is read as the template's own values are }
    Result := if Parameter.Kind = pkText then Variant(TEdit(Editor).Text) else
      ReportParameterValue(TEdit(Editor).Text);
end;

{ a script's answer into an editor, as a given value is shown in it }
procedure TReportPromptDialog.SetEditor(AIndex: Integer; const AValue: Variant);
begin
  var Editor := FEditors[AIndex];
  var IsGiven := not VarIsNull(AValue) and not VarIsEmpty(AValue);
  var Kept: TStringList;
  if Editor is TCheckBox then
    TCheckBox(Editor).Checked := IsGiven and
      (VarIsStr(AValue) and SameText(VarToStr(AValue), 'true') or not VarIsStr(AValue) and Boolean(AValue))
  else if Editor is TDateTimePicker then
  begin
    var Asked: Variant := if VarIsStr(AValue) then ReportParameterValue(VarToStr(AValue)) else AValue;
    if VarIsType(Asked, varDate) then
      TDateTimePicker(Editor).Date := VarToDateTime(Asked)
    else if TDateTimePicker(Editor).AllowEmpty then
      TDateTimePicker(Editor).Clear;
  end
  else if FChoiceValues.TryGetValue(Editor, Kept) then
  begin
    var Place := if IsGiven then Kept.IndexOf(VarToStr(AValue)) else -1;
    if Editor is TComboBox then
      TComboBox(Editor).ItemIndex := Place
    else if Editor is TRadioGroup then
      TRadioGroup(Editor).ItemIndex := Place
    else
      TListBox(Editor).SelectedIndex := Place;
  end
  else
    TEdit(Editor).Text := if not IsGiven then '' else if VarIsType(AValue, varDate) then
      FormatDateTime('yyyy"-"mm"-"dd', VarToDateTime(AValue)) else VarToStr(AValue);
end;

function SameAnswer(const ALeft, ARight: Variant): Boolean;
begin
  var LeftNone := VarIsNull(ALeft) or VarIsEmpty(ALeft);
  var RightNone := VarIsNull(ARight) or VarIsEmpty(ARight);
  if LeftNone or RightNone then
    Exit(LeftNone and RightNone);
  if VarIsType(ALeft, varDate) or VarIsType(ARight, varDate) then
    Exit(VarIsType(ALeft, varDate) and VarIsType(ARight, varDate) and (VarToDateTime(ALeft) = VarToDateTime(ARight)));
  Result := VarToStr(ALeft) = VarToStr(ARight);
end;

type
  { no rows yet: the script of a dialog has the parameters }
  TPromptHost = class(TReportScriptHost)
  private
    FDialog: TReportPromptDialog;
  public
    constructor Create(ADialog: TReportPromptDialog);
    function Value(const AExpression: string): Variant; override;
    function FindField(const AName: string; out AValue: Variant): Boolean; override;
    function FindParameter(const AName: string; out AValue: Variant): Boolean; override;
    function FindRows(const AName: string): TReportTable; override;
    procedure Log(const AText: string); override;
  end;

function TPromptHost.FindRows(const AName: string): TReportTable;
begin
  raise EReportEngine.Create(SRes(@SPromptNoRows, ['rows()']));
end;

constructor TPromptHost.Create(ADialog: TReportPromptDialog);
begin
  inherited Create;
  FDialog := ADialog;
end;

function TPromptHost.Value(const AExpression: string): Variant;
begin
  raise EReportEngine.Create(SRes(@SPromptNoRows, ['value()']));
end;

function TPromptHost.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  raise EReportEngine.Create(SRes(@SPromptNoRows, ['row']));
end;

{ as the editors hold them now, else what was answered before, else the template's own }
function TPromptHost.FindParameter(const AName: string; out AValue: Variant): Boolean;
begin
  var Ignored: string;
  for var I := 0 to FDialog.FParameters.Count - 1 do
    if SameText(FDialog.FParameters[I].Name, AName) then
    begin
      AValue := FDialog.EditorAnswer(I, Ignored);
      Exit(True);
    end;
  if FDialog.FGiven.TryGetValue(LowerCase(AName), AValue) then
    Exit(True);
  var Parameter := FDialog.FDocument.FindParameter(AName);
  Result := Parameter <> nil;
  if Result then
    AValue := ReportParameterValue(Parameter.Value);
end;

procedure TPromptHost.Log(const AText: string);
begin
end;

{ A function of the template's script for the dialog: an object with the parameters this dialog asks, as their
  editors hold them, and "sender". What the function left in a parameter goes into its editor. The result: what
  the function gave back; Unassigned when there is no such handler or no script engine }
function TReportPromptDialog.FireEvent(const AHandler, ASender: string): Variant;
begin
  Result := Unassigned;
  var Name := Trim(AHandler);
  if (Name = '') or FFiring or (FDocument = nil) or not Assigned(ReportScriptFactory) or
    (Trim(FDocument.Script.Text) = '') then
    Exit;
  if FScript = nil then
    FScript := ReportScriptFactory(FDocument.Script.Text, TPromptHost.Create(Self),
      Cardinal(TThread.GetTickCount64 and $FFFFFFFF));
  if not FScript.HasFunction(Name) then
    raise EReportEngine.CreateFmt(SRes(@SPromptNoHandler), [Name]);

  var Names: TArray<string> := ['sender'];
  var Values: TArray<Variant> := [ASender];
  var Before: TArray<Variant>;
  for var I := 0 to FParameters.Count - 1 do
  begin
    var Problem: string;
    Names := Names + [FParameters[I].Name];
    Values := Values + [EditorAnswer(I, Problem)];
  end;
  Before := Copy(Values);

  FFiring := True;
  try
    Result := FScript.CallWith(Name, Names, 1, Values);
    for var I := 0 to FParameters.Count - 1 do
      if not SameAnswer(Before[I + 1], Values[I + 1]) then
        SetEditor(I, Values[I + 1]);
  finally
    FFiring := False;
  end;
end;

{ False, or a text: the function does not let the dialog go; a text is told }
function TReportPromptDialog.Refuses(const AAnswer: Variant; out AProblem: string): Boolean;
begin
  AProblem := '';
  Result := (VarType(AAnswer) = varBoolean) and not Boolean(AAnswer) or VarIsStr(AAnswer) and (VarToStr(AAnswer) <> '');
  if Result and VarIsStr(AAnswer) then
    AProblem := VarToStr(AAnswer);
end;

function TReportPromptDialog.Accept(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
begin
  var Checked := TDictionary<string, Variant>.Create;
  try
    Result := Read(Checked, AProblem);
    if Result and (FLayout <> nil) then
      Result := not Refuses(FireEvent(FLayout.OnAccept, FLayout.Name), AProblem);
    { what the function wrote is what is answered }
    if Result and (AValues <> nil) then
      Result := Read(AValues, AProblem);
  finally
    Checked.Free;
  end;
end;

procedure TReportPromptDialog.Tell(const AProblem: string);
begin
  if (AProblem <> '') and Visible then
    TMessageDialog.Error(AProblem);
end;

procedure TReportPromptDialog.EditorChanged(ASender: TObject);
begin
  var Handler: string;
  if FFiring or not FHandlers.TryGetValue(ASender, Handler) then
    Exit;
  try
    FireEvent(Handler, FSenders[ASender]);
  except
    { the reader stopped the report }
    on EReportCancelled do
      ModalResult := mrCancel;
    on Error: Exception do
      if Visible then
        TMessageDialog.Error(Error.Message)
      else
        raise;
  end;
end;

procedure TReportPromptDialog.ListChanged(ASender: TObject; AIndex: Integer);
begin
  EditorChanged(ASender);
end;

{ a button of the dialog: what its function says may keep the dialog open }
procedure TReportPromptDialog.ButtonClicked(ASender: TObject);
begin
  var Handler: string;
  if not FHandlers.TryGetValue(ASender, Handler) then
    Exit;
  var Problem: string;
  try
    FRefused := Refuses(FireEvent(Handler, FSenders[ASender]), Problem);
  except
    on EReportCancelled do
      ModalResult := mrCancel;
    on Error: Exception do
    begin
      if not Visible then
        raise;
      FRefused := True;
      Problem := Error.Message;
    end;
  end;
  Tell(Problem);
end;

procedure TReportPromptDialog.Watch(AControl: TControl; AModel: TReportDialogControl);
begin
  FSenders.AddOrSetValue(AControl, AModel.Name);
  if AModel.Kind = dkButton then
  begin
    if Trim(AModel.OnClick) <> '' then
    begin
      FHandlers.AddOrSetValue(AControl, AModel.OnClick);
      TButton(AControl).OnClick := ButtonClicked;
    end;
    Exit;
  end;
  if Trim(AModel.OnChange) = '' then
    Exit;
  FHandlers.AddOrSetValue(AControl, AModel.OnChange);
  { each kind's own way of saying the reader changed it; what the program sets is not told (as in Delphi), except
    by an edit and a check box, and FFiring keeps those from calling the function again }
  if AControl is TListBox then
    TListBox(AControl).OnSelect := ListChanged
  else if AControl is TRadioGroup then
    TRadioGroup(AControl).OnClick := EditorChanged
  else if AControl is TComboBox then
    TComboBox(AControl).OnChange := EditorChanged
  else if AControl is TDateTimePicker then
    TDateTimePicker(AControl).OnChange := EditorChanged
  else if AControl is TCheckBox then
    TCheckBox(AControl).OnChange := EditorChanged
  else if AControl is TEdit then
    TEdit(AControl).OnChange := EditorChanged;
end;

function TReportPromptDialog.Read(AValues: TDictionary<string, Variant>; out AProblem: string): Boolean;
begin
  AProblem := '';
  var Answers: TArray<Variant>;
  SetLength(Answers, FParameters.Count);

  for var I := 0 to FParameters.Count - 1 do
  begin
    var Parameter := FParameters[I];
    var Answer := EditorAnswer(I, AProblem);
    if AProblem <> '' then
      Exit(False);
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
  var Refused := FRefused;
  FRefused := False;
  if ModalResult <> mrOk then
    Exit;
  { its button's function said no, and has told why }
  if Refused then
  begin
    ACanClose := False;
    Exit;
  end;
  var Problem: string;
  try
    ACanClose := Accept(nil, Problem);
  except
    on EReportCancelled do
    begin
      ModalResult := mrCancel;
      Exit;
    end;
  end;
  if not ACanClose then
    Tell(Problem);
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
  ReportPromptResStrings: array[0..4] of TResStringItem;

initialization
  ReportPromptResStrings[0].Res := @SPromptCaption; ReportPromptResStrings[0].Name := 'SPromptCaption';
  ReportPromptResStrings[1].Res := @SPromptRequired; ReportPromptResStrings[1].Name := 'SPromptRequired';
  ReportPromptResStrings[2].Res := @SPromptNotNumber; ReportPromptResStrings[2].Name := 'SPromptNotNumber';
  ReportPromptResStrings[3].Res := @SPromptNoHandler; ReportPromptResStrings[3].Name := 'SPromptNoHandler';
  ReportPromptResStrings[4].Res := @SPromptNoRows; ReportPromptResStrings[4].Name := 'SPromptNoRows';
  RegisterLangStrings('Vcl.ReportPrompt', ReportPromptResStrings);

finalization
  UnregisterLangStrings(ReportPromptResStrings);

end.
