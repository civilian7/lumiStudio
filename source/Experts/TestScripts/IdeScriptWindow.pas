unit IdeScriptWindow;

{ The test script window: TScriptView beside the IDE's main window, never in its editor area. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Forms, IdeScriptSite, IdeScriptView;
{$ENDREGION}

type
  { One window for the project that is open; it follows the IDE to another project. Closing frees it. }
  TScriptWindow = class(TForm)
  strict private
    FView: TScriptView;
    procedure Activated(ASender: TObject);
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
    procedure AskClose(ASender: TObject; var ACanClose: Boolean);
    procedure KeyPressed(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure ShowTitle(ASender: TObject);
  public
    { ASite is freed with the window. }
    constructor Create(AOwner: TComponent; ASite: TScriptSite); reintroduce;
    { Shows the window in front, also when it was minimized. }
    procedure Present;
    property View: TScriptView read FView;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Lang, Vcl.Controls, IdeScriptStrings;
{$ENDREGION}

constructor TScriptWindow.Create(AOwner: TComponent; ASite: TScriptSite);
begin
  inherited CreateNew(AOwner);
  Caption := SRes(@SScriptTitle);
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  Width := Min(ScaleValue(1240), Screen.WorkAreaWidth);
  Height := Min(ScaleValue(720), Screen.WorkAreaHeight);
  KeyPreview := True;
  OnKeyDown := KeyPressed;
  OnActivate := Activated;
  OnClose := Closing;
  OnCloseQuery := AskClose;
  FView := TScriptView.Create(Self, ASite);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.OnProjectShown := ShowTitle;
end;

procedure TScriptWindow.ShowTitle(ASender: TObject);
begin
  Caption := (if FView.Folder = '' then '' else ExtractFileName(ExcludeTrailingPathDelimiter(FView.Folder)) + ' - ') + SRes(@SScriptTitle);
end;

procedure TScriptWindow.Present;
begin
  if WindowState = wsMinimized then
    WindowState := wsNormal;
  Show;
  BringToFront;
  FView.FollowProject;
end;

procedure TScriptWindow.Activated(ASender: TObject);
begin
  FView.FollowProject;
end;

procedure TScriptWindow.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

procedure TScriptWindow.AskClose(ASender: TObject; var ACanClose: Boolean);
begin
  ACanClose := FView.CanClose;
end;

procedure TScriptWindow.KeyPressed(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if FView.HandleKey(AKey, AShift) then
    AKey := 0;
end;

end.
