unit IdeTaskWindow;

{ The task board's own window: TTaskBoardView beside the IDE's main window, never in its editor area. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Forms, IdeTaskView;
{$ENDREGION}

type
  { One window for the project that is open; it follows the IDE to another project. Closing frees it. }
  TTaskBoardWindow = class(TForm)
  strict private
    FView: TTaskBoardView;
    procedure Activated(ASender: TObject);
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
    procedure AskClose(ASender: TObject; var ACanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    { Goes to the project that is open now and puts its name in the title. Call it after View's events are set. }
    procedure FollowProject;
    { Shows the window in front, also when it was minimized. }
    procedure Present;
    property View: TTaskBoardView read FView;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Lang, Vcl.Controls, IdeTaskStrings;
{$ENDREGION}

constructor TTaskBoardWindow.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := SRes(@SBoardTitle);
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  { the features and the five usual columns }
  Width := Min(ScaleValue(1450), Screen.WorkAreaWidth);
  Height := ScaleValue(720);
  OnActivate := Activated;
  OnClose := Closing;
  OnCloseQuery := AskClose;
  FView := TTaskBoardView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;
  ActiveControl := FView.Board;
end;

procedure TTaskBoardWindow.FollowProject;
begin
  FView.FollowProject;
  var Folder := if FView.Store <> nil then FView.Store.Root else '';
  Caption := (if Folder = '' then '' else ExtractFileName(ExcludeTrailingPathDelimiter(Folder)) + ' - ') + SRes(@SBoardTitle);
end;

procedure TTaskBoardWindow.Present;
begin
  FollowProject;
  if WindowState = wsMinimized then
    WindowState := wsNormal;
  Show;
  BringToFront;
end;

procedure TTaskBoardWindow.Activated(ASender: TObject);
begin
  FollowProject;
end;

procedure TTaskBoardWindow.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

{ a task is edited or verified: what runs holds the board }
procedure TTaskBoardWindow.AskClose(ASender: TObject; var ACanClose: Boolean);
begin
  ACanClose := not FView.IsBusy;
end;

end.
