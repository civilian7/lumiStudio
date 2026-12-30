unit Vcl.EditMenu;

// The standard right click menu shared by edit controls (TEdit, TMemo and so on).
//
// This one unit owns the item set, order, captions, icons and shortcut labels. A control only tells
// "what can be done now" and receives and executes the command the user chose.
// The purpose is to prevent each control from having a slightly different edit menu.

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

resourcestring
  SEditMenuUndo = '실행 취소';
  SEditMenuCut = '잘라내기';
  SEditMenuCopy = '복사';
  SEditMenuPaste = '붙여넣기';
  SEditMenuDelete = '삭제';
  SEditMenuSelectAll = '모두 선택';

type
  /// <summary>Commands the standard edit menu provides.</summary>
  TEditMenuCommand = (
    /// <summary>Undoes the last edit.</summary>
    emcUndo,
    /// <summary>Cuts the selection to the clipboard.</summary>
    emcCut,
    /// <summary>Copies the selection to the clipboard.</summary>
    emcCopy,
    /// <summary>Inserts the clipboard text at the caret position.</summary>
    emcPaste,
    /// <summary>Deletes the selection (not put on the clipboard).</summary>
    emcDelete,
    /// <summary>Selects all.</summary>
    emcSelectAll
  );

  /// <summary>Set of commands that can be executed now.</summary>
  /// <remarks>
  ///   Warning: commands not in here still stay in the menu and show grayed - if items appeared and disappeared the
  ///   position would change every time and the hand could not memorize it. This is standard Windows behavior.
  /// </remarks>
  TEditMenuCommands = set of TEditMenuCommand;

  /// <summary>Handler that executes the command chosen in the menu.</summary>
  TEditMenuExecEvent = procedure(ACommand: TEditMenuCommand) of object;

/// <summary>Shows the standard edit menu at screen coordinates.</summary>
/// <param name="AScreenPos">Screen coordinates where the top left corner of the menu is placed.</param>
/// <param name="AEnabled">Commands that can be executed now. The rest are shown grayed.</param>
/// <param name="AExec">Called when the user chooses an item. If nil the menu is not shown.</param>
/// <remarks>
///   Does not return until the menu is closed (modal). <paramref name="AExec"/> is called after the menu has closed,
///   so it is safe to show a modal window inside it.
/// </remarks>
procedure PopupEditMenu(const AScreenPos: TPoint;
  const AEnabled: TEditMenuCommands; const AExec: TEditMenuExecEvent);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Bar,
  System.Lang;
{$ENDREGION}

{ 항목 하나를 붙인다. 실행할 명령은 <b>Tag</b> 에 실어 두고 클릭 핸들러는 하나만 쓴다. }
procedure AddEditCmd(AMenu: TPopupMenu; const AClick: TMenuClickEvent;
  const AEnabled: TEditMenuCommands; ACommand: TEditMenuCommand;
  const ACaption, AShortcut, AIcon: string);
begin
  var LItem := AMenu.AddItem(ACaption, AClick, AShortcut, AIcon);
  LItem.Tag := Ord(ACommand);
  { 치던 글을 다룬다 — 값이 되지 못하는 글도 복사하고 되돌릴 수 있어야 한다 }
  LItem.FinishesEdit := False;
  LItem.Enabled := ACommand in AEnabled;
end;

procedure PopupEditMenu(const AScreenPos: TPoint;
  const AEnabled: TEditMenuCommands; const AExec: TEditMenuExecEvent);
var
  { 주의: 클로저가 캡처할 것은 var 블록에 둔다 — 인라인 변수는 캡처할 수 없다. }
  LExec: TEditMenuExecEvent;
  LClick: TMenuClickEvent;
begin
  if not Assigned(AExec) then
  begin
    Exit;
  end;

  LExec := AExec;

  { 주의: 클로저를 <b>하나만</b> 만들고 어떤 명령인지는 눌린 항목의 Tag 에서 읽는다.
    항목마다 클로저를 만들면 같은 스코프의 지역변수를 슬롯 단위로 공유해 전부
    마지막 값 하나로 수렴한다(델파이 클로저 캡처의 함정). }
  LClick :=
    procedure(ASender: TObject)
    begin
      if ASender is TMenuItem then
      begin
        LExec(TEditMenuCommand(Integer(TMenuItem(ASender).Tag)));
      end;
    end;

  var LMenu := TPopupMenu.Create(nil);
  try
    AddEditCmd(LMenu, LClick, AEnabled, emcUndo, SRes(@SEditMenuUndo), 'Ctrl+Z', 'edit-undo');
    LMenu.AddSeparator;
    AddEditCmd(LMenu, LClick, AEnabled, emcCut, SRes(@SEditMenuCut), 'Ctrl+X', 'edit-cut');
    AddEditCmd(LMenu, LClick, AEnabled, emcCopy, SRes(@SEditMenuCopy), 'Ctrl+C', 'edit-copy');
    AddEditCmd(LMenu, LClick, AEnabled, emcPaste, SRes(@SEditMenuPaste), 'Ctrl+V', 'edit-paste');
    AddEditCmd(LMenu, LClick, AEnabled, emcDelete, SRes(@SEditMenuDelete), 'Del', 'trash');
    LMenu.AddSeparator;
    AddEditCmd(LMenu, LClick, AEnabled, emcSelectAll, SRes(@SEditMenuSelectAll), 'Ctrl+A', 'select-all');

    LMenu.Popup(AScreenPos.X, AScreenPos.Y);
  finally
    { 메뉴가 닫히고 클릭 핸들러까지 끝난 뒤라 지금 해제해도 안전하다. }
    LMenu.Free;
  end;
end;

var
  EditMenuResStrings: array[0..5] of TResStringItem;

initialization
  EditMenuResStrings[0].Res := @SEditMenuUndo; EditMenuResStrings[0].Name := 'SEditMenuUndo';
  EditMenuResStrings[1].Res := @SEditMenuCut; EditMenuResStrings[1].Name := 'SEditMenuCut';
  EditMenuResStrings[2].Res := @SEditMenuCopy; EditMenuResStrings[2].Name := 'SEditMenuCopy';
  EditMenuResStrings[3].Res := @SEditMenuPaste; EditMenuResStrings[3].Name := 'SEditMenuPaste';
  EditMenuResStrings[4].Res := @SEditMenuDelete; EditMenuResStrings[4].Name := 'SEditMenuDelete';
  EditMenuResStrings[5].Res := @SEditMenuSelectAll; EditMenuResStrings[5].Name := 'SEditMenuSelectAll';
  RegisterLangStrings('Vcl.EditMenu', EditMenuResStrings);

finalization
  UnregisterLangStrings(EditMenuResStrings);

end.
