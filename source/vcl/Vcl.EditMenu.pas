unit Vcl.EditMenu;

// 편집 컨트롤(TEdit·TMemo 등)이 공유하는 표준 오른쪽 클릭 메뉴.
//
// 항목 구성·순서·캡션·아이콘·단축키 표기를 이 유닛 하나가 소유한다. 컨트롤은
// "지금 무엇을 할 수 있는지"만 알려 주고 사용자가 고른 명령을 받아 실행한다.
// 컨트롤마다 조금씩 다른 편집 메뉴가 생기는 것을 막는 것이 목적이다.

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
  /// <summary>표준 편집 메뉴가 제공하는 명령.</summary>
  TEditMenuCommand = (
    /// <summary>마지막 편집을 되돌린다.</summary>
    emcUndo,
    /// <summary>선택 영역을 잘라내 클립보드에 넣는다.</summary>
    emcCut,
    /// <summary>선택 영역을 클립보드에 복사한다.</summary>
    emcCopy,
    /// <summary>클립보드의 텍스트를 캐럿 위치에 넣는다.</summary>
    emcPaste,
    /// <summary>선택 영역을 지운다(클립보드에 넣지 않는다).</summary>
    emcDelete,
    /// <summary>전체를 선택한다.</summary>
    emcSelectAll
  );

  /// <summary>지금 실행할 수 있는 명령의 집합.</summary>
  /// <remarks>
  ///   주의: 여기 없는 명령도 <b>메뉴에는 남고 회색으로 보인다</b> — 항목이 나타났다
  ///   사라지면 자리가 매번 바뀌어 손이 위치를 기억하지 못한다. 윈도우 표준 동작이다.
  /// </remarks>
  TEditMenuCommands = set of TEditMenuCommand;

  /// <summary>메뉴에서 고른 명령을 실행하는 핸들러.</summary>
  TEditMenuExecEvent = procedure(ACommand: TEditMenuCommand) of object;

/// <summary>표준 편집 메뉴를 화면 좌표에 띄웁니다.</summary>
/// <param name="AScreenPos">메뉴 왼쪽 위 모서리가 놓일 <b>화면</b> 좌표.</param>
/// <param name="AEnabled">지금 실행할 수 있는 명령들. 나머지는 회색으로 표시됩니다.</param>
/// <param name="AExec">사용자가 항목을 고르면 호출됩니다. nil 이면 메뉴를 띄우지 않습니다.</param>
/// <remarks>
///   메뉴가 닫힐 때까지 반환하지 않습니다(모달). <paramref name="AExec"/> 는 메뉴가
///   닫힌 <b>뒤에</b> 호출되므로, 안에서 다시 모달 창을 띄워도 안전합니다.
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
