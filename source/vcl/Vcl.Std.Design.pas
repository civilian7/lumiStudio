unit Vcl.Std.Design;

{ The component editors of vclctrls that change the component itself (Delphi's): the page control's and a page's
  (new, next, previous, delete page), the tool bar's (new button, new separator), the calendars' (Korean holidays). A double click stays the
  default event's (TDefaultEditor). In the design package dclvclctrls. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer, Vcl.PageControl, Vcl.CalendarOptions;
{$ENDREGION}

type
  { TPageControl's, and a page's (TPageTabSheet: Delete Page too) }
  TPageControlEditor = class(TDefaultEditor)
  private
    function Pages: TPageControl;
    procedure NewPage;
    procedure ShowPage(AIndex: Integer);
    procedure DeletePage;
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure PrepareItem(AIndex: Integer; AItem: TVerbItem); override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  TToolBarEditor = class(TDefaultEditor)
  private
    procedure ConvertItems(AComponent: TComponent);
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a control with calendar settings (WeekOptions: the month calendar, the date pickers, the scheduler) }
  TCalendarEditor = class(TDefaultEditor)
  private
    function Options: TCalendarWeekOptions;
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure PrepareItem(AIndex: Integer; AItem: TVerbItem); override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.TypInfo, System.Lang,
  Vcl.Bar, Vcl.ToolButton, Vcl.Edit, Vcl.ComboBox, Vcl.Labels;
{$ENDREGION}

resourcestring
  SVerbNewPage = '새 페이지';
  SVerbNextPage = '다음 페이지';
  SVerbPreviousPage = '이전 페이지';
  SVerbDeletePage = '페이지 삭제';
  SVerbNewButton = '새 단추';
  SVerbNewSeparator = '새 구분선';
  SVerbNewCheck = '새 체크 단추';
  SVerbNewDropDown = '새 드롭다운 단추';
  SVerbNewGap = '새 간격';
  SVerbNewEdit = '새 입력 칸';
  SVerbNewCombo = '새 콤보 상자';
  SVerbNewLabel = '새 레이블';
  SVerbConvertItems = '항목을 단추 컨트롤로 바꾸기';
  SVerbKoreanHolidays = '한국 공휴일 표시';

var
  Verbs: array[0..13] of TResStringItem;

function TPageControlEditor.Pages: TPageControl;
begin
  Result := if Component is TPageTabSheet then TPageTabSheet(Component).PageControl else Component as TPageControl;
end;

function TPageControlEditor.GetVerbCount: Integer;
begin
  Result := if Component is TPageTabSheet then 4 else 3;
end;

function TPageControlEditor.GetVerb(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := SRes(@SVerbNewPage);
    1: Result := SRes(@SVerbNextPage);
    2: Result := SRes(@SVerbPreviousPage);
  else
    Result := SRes(@SVerbDeletePage);
  end;
end;

function TPageControlEditor.GetVerbIcon(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := 'add';
    1: Result := 'chevron-right';
    2: Result := 'chevron-left';
  else
    Result := 'trash';
  end;
end;

procedure TPageControlEditor.PrepareItem(AIndex: Integer; AItem: TVerbItem);
begin
  if AIndex in [1, 2] then
    AItem.Enabled := Assigned(Pages) and (Pages.PageCount > 1);
end;

procedure TPageControlEditor.ExecuteVerb(AIndex: Integer);
begin
  if Pages = nil then
    Exit;
  case AIndex of
    0: NewPage;
    1: ShowPage(Pages.ActiveTabIndex + 1);
    2: ShowPage(Pages.ActiveTabIndex - 1);
  else
    DeletePage;
  end;
end;

procedure TPageControlEditor.NewPage;
begin
  var Control := Pages;
  var Number := 1;
  while Designer.Form.FindComponent('TabSheet' + IntToStr(Number)) <> nil do
    Inc(Number);
  var Sheet := TPageTabSheet.Create(Designer.Form);
  Sheet.Name := 'TabSheet' + IntToStr(Number);
  Control.AddTabSheet(Sheet, Sheet.Name);
  Designer.Select(Sheet);
  Designer.Modified;
end;

{ AIndex around the ends (Delphi's Next Page goes from the last to the first) }
procedure TPageControlEditor.ShowPage(AIndex: Integer);
begin
  var Control := Pages;
  if Control.PageCount = 0 then
    Exit;
  Control.ActiveTabIndex := (AIndex + Control.PageCount) mod Control.PageCount;
  Designer.Select(Control.ActivePage);
  Designer.Modified;
end;

{ the page with what is on it, as the designer deletes (an inherited one stays) }
procedure TPageControlEditor.DeletePage;
begin
  var Control := Pages;
  Designer.Select(TPageTabSheet(Component));
  if Designer.DeleteSelected then
    Designer.Select(Control);
end;

const
  { the tool bar's verbs, in menu order: what each makes (a TToolButton of a kind, or another control) }
  CToolVerbCount = 9;

function TToolBarEditor.GetVerbCount: Integer;
begin
  Result := CToolVerbCount;
end;

function TToolBarEditor.GetVerb(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := SRes(@SVerbNewButton);
    1: Result := SRes(@SVerbNewCheck);
    2: Result := SRes(@SVerbNewDropDown);
    3: Result := SRes(@SVerbNewSeparator);
    4: Result := SRes(@SVerbNewGap);
    5: Result := SRes(@SVerbNewEdit);
    6: Result := SRes(@SVerbNewCombo);
    7: Result := SRes(@SVerbNewLabel);
  else
    Result := SRes(@SVerbConvertItems);
  end;
end;

function TToolBarEditor.GetVerbIcon(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := 'add';
    1: Result := 'check';
    2: Result := 'chevron-down';
    3: Result := 'border-left';
    5: Result := 'edit';
  else
    Result := '';
  end;
end;

{ The buttons a bar keeps as its Items (the old way: not controls, so not picked, dragged or named by the designer)
  become TToolButton controls, in their order, with what they showed and did. Items that hold more (a command, an
  action, sub-items, a text or a host) stay. }
procedure TToolBarEditor.ConvertItems(AComponent: TComponent);
begin
  var ABar := TToolBar(AComponent);
  var Plain: TArray<TToolItem> := [];
  for var I := 0 to ABar.Items.Count - 1 do
  begin
    var Item := ABar.Items[I];
    if (Item.ItemType in [tisButton, tisToggle, tisDropdown, tisSeparator, tisSpacer]) and (Item.Control = nil) and
      not Item.IsTransientItem and (Item.CommandName = '') and (Item.Action = nil) and (Item.SubItems.Count = 0) then
      Plain := Plain + [Item];
  end;
  var Left := 0;
  for var Item in Plain do
  begin
    var Button := TToolButton(Designer.AddControl(TToolButton, ABar, Left, 0));
    case Item.ItemType of
      tisToggle: Button.Kind := tbkCheck;
      tisDropdown: Button.Kind := tbkDropDown;
      tisSeparator: Button.Kind := tbkDivider;
      tisSpacer: Button.Kind := tbkSeparator;
    end;
    Button.Caption := Item.Caption;
    Button.IconName := Item.IconName;
    Button.ImageIndex := Item.ImageIndex;
    Button.Hint := Item.Hint;
    Button.Enabled := Item.Enabled;
    Button.Visible := Item.Visible;
    Button.OnClick := Item.OnClick;
    if Item.Width > 0 then
    begin
      Button.AutoFit := False;
      Button.Width := Item.Width;
    end;
    Inc(Left, 1000);
  end;
  for var I := ABar.Items.Count - 1 downto 0 do
  begin
    var Doomed := False;
    for var Item in Plain do
      if ABar.Items[I] = Item then
        Doomed := True;
    if Doomed then
      ABar.Items.Delete(I);
  end;
  Designer.Modified;
end;

procedure TToolBarEditor.ExecuteVerb(AIndex: Integer);
begin
  { a control of the form like any other (named, selectable, with events): the bar takes it in, at its end }
  var Bar := TToolBar(Component);
  if AIndex = 8 then
  begin
    ConvertItems(Bar);
    Exit;
  end;
  { a bar of old Items takes the new control among them: they become controls first, or the new one could not
    be put before or after them }
  ConvertItems(Bar);
  case AIndex of
    0..4:
    begin
      var Button := TToolButton(Designer.AddControl(TToolButton, Bar, Bar.Width, 0));
      case AIndex of
        1: Button.Kind := tbkCheck;
        2: Button.Kind := tbkDropDown;
        3:
        begin
          Button.Kind := tbkDivider;
          Button.Caption := '';
        end;
        4:
        begin
          Button.Kind := tbkSeparator;
          Button.Caption := '';
        end;
      end;
    end;
    { a tool bar's input is not a form's: narrower than the 200 a form gets }
    5: Designer.AddControl(TEdit, Bar, Bar.Width, 0).Width := 120;
    6: Designer.AddControl(TComboBox, Bar, Bar.Width, 0).Width := 120;
  else
    Designer.AddControl(TLabel, Bar, Bar.Width, 0);
  end;
end;

function TCalendarEditor.Options: TCalendarWeekOptions;
begin
  Result := GetObjectProp(Component, 'WeekOptions') as TCalendarWeekOptions;
end;

function TCalendarEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TCalendarEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbKoreanHolidays);
end;

function TCalendarEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'field-date';
end;

procedure TCalendarEditor.PrepareItem(AIndex: Integer; AItem: TVerbItem);
begin
  AItem.Checked := Options.UseKoreanHolidays;
end;

procedure TCalendarEditor.ExecuteVerb(AIndex: Integer);
begin
  Options.UseKoreanHolidays := not Options.UseKoreanHolidays;
  Designer.Modified;
end;

initialization
  Verbs[0].Res := @SVerbNewPage; Verbs[0].Name := 'SVerbNewPage';
  Verbs[1].Res := @SVerbNextPage; Verbs[1].Name := 'SVerbNextPage';
  Verbs[2].Res := @SVerbPreviousPage; Verbs[2].Name := 'SVerbPreviousPage';
  Verbs[3].Res := @SVerbDeletePage; Verbs[3].Name := 'SVerbDeletePage';
  Verbs[4].Res := @SVerbNewButton; Verbs[4].Name := 'SVerbNewButton';
  Verbs[5].Res := @SVerbNewSeparator; Verbs[5].Name := 'SVerbNewSeparator';
  Verbs[6].Res := @SVerbNewCheck; Verbs[6].Name := 'SVerbNewCheck';
  Verbs[7].Res := @SVerbNewDropDown; Verbs[7].Name := 'SVerbNewDropDown';
  Verbs[8].Res := @SVerbNewGap; Verbs[8].Name := 'SVerbNewGap';
  Verbs[9].Res := @SVerbNewEdit; Verbs[9].Name := 'SVerbNewEdit';
  Verbs[10].Res := @SVerbNewCombo; Verbs[10].Name := 'SVerbNewCombo';
  Verbs[11].Res := @SVerbNewLabel; Verbs[11].Name := 'SVerbNewLabel';
  Verbs[12].Res := @SVerbConvertItems; Verbs[12].Name := 'SVerbConvertItems';
  Verbs[13].Res := @SVerbKoreanHolidays; Verbs[13].Name := 'SVerbKoreanHolidays';
  RegisterLangStrings('Vcl.Std.Design', Verbs);

finalization
  { the strings live in this package: off the registry before it is unloaded }
  UnregisterLangStrings(Verbs);

end.
