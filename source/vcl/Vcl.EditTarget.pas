/// <summary>
///   Contract for asking the focused control about standard edit actions (cut, copy, paste, delete, select all)
///   and commanding them.
/// </summary>
/// <remarks>
///   <para>Warning: why a contract is needed - edit controls each had methods such as <c>CopyToClipboard</c>, with
///   names that happened to match, but there was no way to call them from outside. So to put a "Copy" button on a
///   toolbar the app had to identify every control type, and fix that check again whenever a new edit control
///   appeared.</para>
///
///   <para>Warning: asking is separate from commanding. To gray a button you need to know "can it be done now", and
///   learning that from the return value of the action function would be after it had already run.
///   That is why <c>CanXxx</c> exists separately.</para>
///
///   <para>An implementation just forwards to existing methods - <c>TEdit</c> and <c>TMemo</c> already have
///   <c>CopyToClipboard</c>, <c>CutToClipboard</c>, <c>PasteFromClipboard</c>, <c>SelectAll</c> and
///   <c>DeleteSelection</c>.</para>
/// </remarks>
unit Vcl.EditTarget;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls;
{$ENDREGION}

type
  /// <summary>Contract implemented by controls that receive standard edit actions.</summary>
  IEditTarget = interface
    ['{2B7E4A19-6C35-4F8D-9A02-5E1D7C3B4F60}']
    /// <summary>Can it be cut now (is there a selection and is it not read only).</summary>
    /// <returns>True if possible.</returns>
    function  CanCut: Boolean;
    /// <summary>Can it be copied now (is there a selection).</summary>
    /// <returns>True if possible.</returns>
    function  CanCopy: Boolean;
    /// <summary>Can it be pasted now (does the clipboard have something usable and is it not read only).</summary>
    /// <returns>True if possible.</returns>
    function  CanPaste: Boolean;
    /// <summary>Can it be deleted now.</summary>
    /// <returns>True if possible.</returns>
    function  CanDelete: Boolean;
    /// <summary>Can everything be selected now (is there content).</summary>
    /// <returns>True if possible.</returns>
    function  CanSelectAll: Boolean;

    /// <summary>Cuts the selection.</summary>
    procedure EditCut;
    /// <summary>Copies the selection.</summary>
    procedure EditCopy;
    /// <summary>Inserts the clipboard content.</summary>
    procedure EditPaste;
    /// <summary>Deletes the selection (not put on the clipboard).</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;
  end;

  /// <summary>Contract implemented by controls that receive undo and redo.</summary>
  /// <remarks>It is split from <see cref="IEditTarget"/> so that controls without an undo record (lists, viewers) do
  /// not carry empty implementations.</remarks>
  IUndoTarget = interface
    ['{5E0C9B21-7A4D-4C36-8F15-2D6B9A3E1C47}']
    /// <summary>Is there an edit to undo.</summary>
    /// <returns>True if there is.</returns>
    function  CanUndo: Boolean;
    /// <summary>Is there an edit to redo.</summary>
    /// <returns>True if there is.</returns>
    function  CanRedo: Boolean;
    /// <summary>Undoes the last edit.</summary>
    procedure EditUndo;
    /// <summary>Redoes the undone edit.</summary>
    procedure EditRedo;
  end;

/// <summary>Finds the edit contract on the control that has focus now.</summary>
/// <remarks>
///   Warning: it walks up the parents - even if focus is on a child inside a control (an internal editor and so on),
///   it connects to the containing control if that implements the contract. Otherwise you get "copy does not work
///   only when the inside is clicked".
/// </remarks>
/// <param name="AControl">Starting control. If <c>nil</c>, starts from <c>Screen.ActiveControl</c>.</param>
/// <returns>The contract found. <c>nil</c> if none.</returns>
function FindEditTarget(AControl: TWinControl = nil): IEditTarget;

/// <summary>Finds the control itself that implements the edit contract - walks up the same way as
/// <see cref="FindEditTarget"/>.</summary>
/// <remarks>Used to also ask the same control for another contract (<see cref="IUndoTarget"/>).</remarks>
/// <param name="AControl">Starting control. If <c>nil</c>, starts from <c>Screen.ActiveControl</c>.</param>
/// <returns>The control found. <c>nil</c> if none.</returns>
function FindEditControl(AControl: TWinControl = nil): TControl;

/// <summary>Whether this is a key that a text editing field uses itself (characters, Del, Backspace, caret movement,
///   Ctrl+C, X, V, A, Z, Y). The field receives such keys before the form's action and menu shortcuts.</summary>
function TextEditingKey(AKey: Word; AShift: TShiftState; AReadOnly, AMultiLine: Boolean): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Vcl.WinForms;
{$ENDREGION}

function TextEditingKey(AKey: Word; AShift: TShiftState; AReadOnly, AMultiLine: Boolean): Boolean;
begin
  Result := False;
  { Alt is a menu's, and AltGr (Ctrl+Alt) writes a character that comes later, as WM_CHAR }
  if ssAlt in AShift then
    Exit;
  var Ctrl := ssCtrl in AShift;
  var Extends := ssShift in AShift;
  case AKey of
    VK_LEFT, VK_RIGHT, VK_HOME, VK_END:
      Result := True;
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT:
      Result := AMultiLine and not Ctrl;
    VK_RETURN:
      Result := AMultiLine and not AReadOnly and (AShift * [ssCtrl, ssShift] = []);
    VK_BACK, VK_DELETE:
      Result := not AReadOnly;
    VK_INSERT:
      Result := (Ctrl and not Extends) or (Extends and not Ctrl and not AReadOnly);
    VK_SPACE, Ord('0')..Ord('9'), VK_NUMPAD0..VK_DIVIDE, VK_OEM_1..VK_OEM_3, VK_OEM_4..VK_OEM_8, VK_OEM_102:
      Result := not Ctrl and not AReadOnly;
    Ord('A')..Ord('Z'):
      if not Ctrl then
        Result := not AReadOnly
      else if Extends then
        Result := (AKey = Ord('Z')) and not AReadOnly
      else
        case AKey of
          Ord('A'), Ord('C'):
            Result := True;
          Ord('X'), Ord('V'), Ord('Z'), Ord('Y'):
            Result := not AReadOnly;
        end;
  end;
end;

function FindEditTarget(AControl: TWinControl): IEditTarget;
begin
  Result := nil;

  var LControl: TControl := AControl;
  if not Assigned(LControl) then
  begin
    LControl := Screen.ActiveControl;
  end;

  while Assigned(LControl) do
  begin
    if Supports(LControl, IEditTarget, Result) then
    begin
      Exit;
    end;

    LControl := LControl.Parent;
  end;

  Result := nil;
end;

function FindEditControl(AControl: TWinControl): TControl;
begin
  Result := AControl;
  if not Assigned(Result) then
  begin
    Result := Screen.ActiveControl;
  end;

  while Assigned(Result) do
  begin
    if Supports(Result, IEditTarget) then
    begin
      Exit;
    end;

    Result := Result.Parent;
  end;
end;

end.
