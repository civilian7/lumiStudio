unit IdeQuickEdit;

{ Delphi's Quick Edit: a small window beside the selected component with the few properties set first (the
  object inspector's rows and editors, so a design package's property editor works here too) and the component
  editor's verbs as buttons. It follows the designer's selection; Esc closes it. }

interface

{$REGION 'uses'}
uses
  System.Classes, System.SysUtils, System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.Forms, Vcl.Buttons, Vcl.Inspector, Vcl.Inspector.Types, Vcl.Designer;
{$ENDREGION}

type
  TQuickEditWindow = class(TDialog)
  private
    FInspector: TObjectInspector;
    FTarget: TComponent;
    FDesigner: TFormDesigner;
    FProperties: TArray<string>;
    FVerbButtons: TObjectList<TButton>;
    function ShowsItem(ASender: TObject; AItem: TInspectorItem): Boolean;
    procedure ValueChanged(ASender: TObject);
    procedure VerbClick(ASender: TObject);
    procedure KeyPressed(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure WindowClose(ASender: TObject; var AAction: TCloseAction);
  protected
    procedure CreateControls; override;
    procedure InitializeNewForm; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor CreateQuickEdit(AOwner: TComponent);
    destructor Destroy; override;
    { shows AComponent of ADesigner's form; nil: nothing }
    procedure Bind(ADesigner: TFormDesigner; AComponent: TComponent);
    { the height its rows and buttons take }
    procedure FitHeight;
    property Inspector: TObjectInspector read FInspector;
    property Target: TComponent read FTarget;
    property VerbButtons: TObjectList<TButton> read FVerbButtons;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.WinForms;
{$ENDREGION}

const
  WindowWidth = 320;
  ButtonHeight = 28;
  RowsMargin = 6;

constructor TQuickEditWindow.CreateQuickEdit(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FVerbButtons := TObjectList<TButton>.Create(True);
  ApplyFormTheme;
  KeyPreview := True;
  OnKeyDown := KeyPressed;
  OnClose := WindowClose;
end;

destructor TQuickEditWindow.Destroy;
begin
  if Assigned(FTarget) then
    FTarget.RemoveFreeNotification(Self);
  FTarget := nil;
  FreeAndNil(FVerbButtons);
  inherited;
end;

procedure TQuickEditWindow.InitializeNewForm;
begin
  inherited;
  Width := WindowWidth;
  Height := 240;
  ContentPadding := 0;
end;

procedure TQuickEditWindow.CreateControls;
begin
  FInspector := TObjectInspector.Create(Self);
  FInspector.Parent := ContentPanel;
  FInspector.Align := alClient;
  FInspector.ShowHeader := False;
  FInspector.OnBeforeAddItem := ShowsItem;
  FInspector.OnValueChanged := ValueChanged;
end;

function TQuickEditWindow.ShowsItem(ASender: TObject; AItem: TInspectorItem): Boolean;
begin
  { a listed property with what is under it (a set's elements, an object's properties) }
  if AItem.Parent <> nil then
    Exit(True);
  for var PropertyName in FProperties do
    if SameText(PropertyName, AItem.Name) then
      Exit(True);
  Result := False;
end;

procedure TQuickEditWindow.Bind(ADesigner: TFormDesigner; AComponent: TComponent);
begin
  FInspector.Component := nil;
  FVerbButtons.Clear;
  if Assigned(FTarget) then
    FTarget.RemoveFreeNotification(Self);
  FDesigner := ADesigner;
  FTarget := AComponent;
  if FTarget = nil then
    Exit;
  FTarget.FreeNotification(Self);
  FProperties := QuickEditProperties(FTarget);
  FInspector.Component := FTarget;
  SetTitle(FTarget.Name + ': ' + FTarget.ClassName);
  var Editor := GetComponentEditor(FTarget, FDesigner);
  if Assigned(Editor) then
    try
      for var I := 0 to Editor.GetVerbCount - 1 do
      begin
        var Verb := TVerbItem.Create(Editor.GetVerb(I));
        try
          Editor.PrepareItem(I, Verb);
          var Button := TButton.Create(nil);
          Button.Parent := ContentPanel;
          Button.Caption := Verb.Caption;
          Button.Enabled := Verb.Enabled;
          Button.Tag := I;
          Button.Height := Sc(ButtonHeight);
          Button.Align := alBottom;
          Button.OnClick := VerbClick;
          FVerbButtons.Add(Button);
        finally
          Verb.Free;
        end;
      end;
    finally
      Editor.Free;
    end;
  { alBottom stacks upwards: the first verb on top }
  for var I := 0 to FVerbButtons.Count - 1 do
    FVerbButtons[I].Top := I * Sc(ButtonHeight) + Height;
  FitHeight;
end;

procedure TQuickEditWindow.FitHeight;
begin
  var Rows := 0;
  for var PropertyName in FProperties do
    if FInspector.VisibleItem(PropertyName) <> nil then
      Inc(Rows);
  var Wanted := Rows * FInspector.ItemHeight + FVerbButtons.Count * Sc(ButtonHeight) + Sc(RowsMargin);
  ClientHeight := Height - ContentPanel.Height + Wanted;
end;

procedure TQuickEditWindow.ValueChanged(ASender: TObject);
begin
  if Assigned(FDesigner) then
    FDesigner.Modified;
end;

procedure TQuickEditWindow.VerbClick(ASender: TObject);
begin
  var VerbIndex := TButton(ASender).Tag;
  var Editor := GetComponentEditor(FTarget, FDesigner);
  if Editor = nil then
    Exit;
  try
    { after the click: a verb may select another component, which makes these buttons anew }
    var Running := Editor;
    Editor := nil;
    Vcl.Base.Forms.Queue(procedure
      begin
        try
          Running.ExecuteVerb(VerbIndex);
        finally
          Running.Free;
        end;
      end);
  finally
    Editor.Free;
  end;
end;

procedure TQuickEditWindow.KeyPressed(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AKey = VK_ESCAPE then
  begin
    AKey := 0;
    Close;
  end;
end;

procedure TQuickEditWindow.WindowClose(ASender: TObject; var AAction: TCloseAction);
begin
  Bind(nil, nil);
  AAction := caHide;
end;

procedure TQuickEditWindow.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FTarget) then
  begin
    FTarget := nil;
    FDesigner := nil;
    FInspector.Component := nil;
    FVerbButtons.Clear;
    Hide;
  end;
end;

end.
