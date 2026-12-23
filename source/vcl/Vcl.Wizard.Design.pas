/// <summary>The component editor of TWizard and its steps: the page control's verbs (new, next, previous, delete).</summary>
unit Vcl.Wizard.Design;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer, Vcl.Wizard;
{$ENDREGION}

type
  { a wizard or a step of it }
  TWizardEditor = class(TDefaultEditor)
  private
    function Wizard: TWizard;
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

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Lang;
{$ENDREGION}

resourcestring
  SVerbNewPage = '새 페이지';
  SVerbNextPage = '다음 페이지';
  SVerbPreviousPage = '이전 페이지';
  SVerbDeletePage = '페이지 삭제';

var
  Verbs: array[0..3] of TResStringItem;

function TWizardEditor.Wizard: TWizard;
begin
  Result := if Component is TWizardPage then TWizardPage(Component).Wizard else Component as TWizard;
end;

function TWizardEditor.GetVerbCount: Integer;
begin
  Result := if Component is TWizardPage then 4 else 3;
end;

function TWizardEditor.GetVerb(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := SRes(@SVerbNewPage);
    1: Result := SRes(@SVerbNextPage);
    2: Result := SRes(@SVerbPreviousPage);
  else
    Result := SRes(@SVerbDeletePage);
  end;
end;

function TWizardEditor.GetVerbIcon(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := 'add';
    1: Result := 'chevron-right';
    2: Result := 'chevron-left';
  else
    Result := 'trash';
  end;
end;

procedure TWizardEditor.PrepareItem(AIndex: Integer; AItem: TVerbItem);
begin
  if AIndex in [1, 2] then
    AItem.Enabled := Assigned(Wizard) and (Wizard.PageCount > 1);
end;

procedure TWizardEditor.ExecuteVerb(AIndex: Integer);
begin
  if Wizard = nil then
    Exit;
  case AIndex of
    0: NewPage;
    1: ShowPage(Wizard.ActiveIndex + 1);
    2: ShowPage(Wizard.ActiveIndex - 1);
  else
    DeletePage;
  end;
end;

procedure TWizardEditor.NewPage;
begin
  var Control := Wizard;
  var Number := 1;
  while Designer.Form.FindComponent('WizardPage' + IntToStr(Number)) <> nil do
    Inc(Number);
  var Page := TWizardPage.Create(Designer.Form);
  Page.Name := 'WizardPage' + IntToStr(Number);
  Page.Parent := Control;
  Page.Title := Page.Name;
  Page.Caption := Page.Name;
  Control.ActiveIndex := Control.PageCount - 1;
  Designer.Select(Page);
  Designer.Modified;
end;

{ AIndex around the ends (the last step's next is the first) }
procedure TWizardEditor.ShowPage(AIndex: Integer);
begin
  var Control := Wizard;
  if Control.PageCount = 0 then
    Exit;
  Control.ActiveIndex := (AIndex + Control.PageCount) mod Control.PageCount;
  Designer.Select(Control.ActivePage);
  Designer.Modified;
end;

{ the page with what is on it, as the designer deletes (an inherited one stays) }
procedure TWizardEditor.DeletePage;
begin
  var Control := Wizard;
  Designer.Select(TWizardPage(Component));
  if Designer.DeleteSelected then
    Designer.Select(Control);
end;

initialization
  Verbs[0].Res := @SVerbNewPage; Verbs[0].Name := 'SVerbNewPage';
  Verbs[1].Res := @SVerbNextPage; Verbs[1].Name := 'SVerbNextPage';
  Verbs[2].Res := @SVerbPreviousPage; Verbs[2].Name := 'SVerbPreviousPage';
  Verbs[3].Res := @SVerbDeletePage; Verbs[3].Name := 'SVerbDeletePage';
  SCRegisterResStrings('Vcl.Wizard.Design', Verbs);

finalization
  { the strings live in this package: off the registry before it is unloaded }
  SCUnregisterResStrings(Verbs);

end.
