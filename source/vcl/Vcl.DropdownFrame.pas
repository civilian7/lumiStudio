/// <summary>
///   Base of frames to put inside a drop-down. Draw the content with the IDE designer and assign it to
///   <c>TDropdownEdit.DropdownControl</c>.
/// </summary>
/// <remarks>
///   The drop-down content can be any <c>TWinControl</c> — this base prepares beforehand what you end up rewriting
///   every time when making it as a frame.
///   <list type="bullet">
///     <item>Closing itself and returning a value (<see cref="Confirm"/> / <see cref="Cancel"/>)</item>
///     <item>Receiving the edit's current value on open (<see cref="PrepareDropdown"/>)</item>
///     <item>Telling the needed height itself (<see cref="DropdownPreferredHeight"/>)</item>
///     <item>Automatic theme and language linking (inherited from <c>TFrame</c>)</item>
///   </list>
///
///   <para>How to use — make a frame inheriting this class and call <c>Confirm(value)</c> at the point the user picks.
///   The host puts that value in <c>Text</c> and closes.</para>
///
///   <code>
///   procedure TframeMyPicker.ItemClick(Sender: TObject);
///   begin
///     Confirm(TButton(Sender).Caption);
///   end;
///
///   // Host side
///   FPicker := TframeMyPicker.Create(Self);
///   Edit.DropdownHeight := 0;            // 0 = use the height the frame decides
///   Edit.DropdownControl := FPicker;
///   </code>
///
///   Warning: the app holds the frame's lifetime. The drop-down only takes <c>Parent</c> on open and releases it on
///   close, never freeing it. On close the window handle is destroyed, so handle state such as scroll position and
///   focus is reset, while values held in fields remain.
/// </remarks>
unit Vcl.DropdownFrame;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.ButtonEdit,
  Vcl.Frame;
{$ENDREGION}

type
  /// <summary>Base of frames used as drop-down content.</summary>
  TDropdownFrame = class(TFrame, IDropdownContent)
  private
    FHost: IDropdownHost;
    FValue: string;
  protected
    { IDropdownContent }
    procedure SetDropdownHost(const AHost: IDropdownHost);
    /// <summary>
    ///   Called just before opening. The edit's current value is in <see cref="Value"/>.
    /// </summary>
    /// <remarks>
    ///   Override in descendants to fit the screen to the current value (highlight the selected item and so on).
    ///   Call <c>inherited</c> first so that <c>Value</c> is filled.
    /// </remarks>
    procedure PrepareDropdown(const AValue: string); virtual;
    /// <summary>
    ///   Height this frame wants (device px). The default is the <c>Height</c> set in the designer.
    /// </summary>
    /// <remarks>
    ///   Warning: the host uses this value only when <c>DropdownHeight</c> is 0 — if content silently overrode the
    ///   height the app specified, it would be "I set a height and it does not take".
    /// </remarks>
    function  DropdownPreferredHeight: Integer; virtual;

    /// <summary>Commits a value and closes the drop-down.</summary>
    /// <param name="AValue">Value to put in the edit.</param>
    /// <remarks>Does nothing if there is no host (being used outside a drop-down).</remarks>
    procedure Confirm(const AValue: string);
    /// <summary>Closes the drop-down without changing the value.</summary>
    procedure Cancel;

    /// <summary>Host that currently opened this frame. <c>nil</c> outside a drop-down.</summary>
    property Host: IDropdownHost read FHost;
  public
    /// <summary>Value the host passed on open (the edit's current text).</summary>
    property Value: string read FValue;
  end;

implementation

{$REGION 'TDropdownFrame'}
procedure TDropdownFrame.SetDropdownHost(const AHost: IDropdownHost);
begin
  FHost := AHost;
end;

procedure TDropdownFrame.PrepareDropdown(const AValue: string);
begin
  FValue := AValue;
end;

function TDropdownFrame.DropdownPreferredHeight: Integer;
begin
  Result := Height;
end;

procedure TDropdownFrame.Confirm(const AValue: string);
begin
  if FHost = nil then
  begin
    Exit;
  end;

  { 주의: 지역 변수로 옮겨 부른다 — AcceptDropdownValue 안에서 드롭다운이 닫히며
    SetDropdownHost(nil) 이 돌아오므로, FHost 를 그대로 쓰면 호출 도중 비워진다. }
  var LHost := FHost;
  LHost.AcceptDropdownValue(AValue);
end;

procedure TDropdownFrame.Cancel;
begin
  if FHost = nil then
  begin
    Exit;
  end;

  var LHost := FHost;
  LHost.CloseDropdown;
end;
{$ENDREGION}

end.
