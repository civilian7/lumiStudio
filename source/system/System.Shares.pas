/// <summary>
///   Reads folders and printers this PC shares, connected users and open files. Changes nothing.
/// </summary>
/// <remarks>
///   <code>
///   for var Item in TShares.List do
///     if not Item.Hidden then
///       Memo1.Lines.Add(Item.Name);
///   </code>
///
///   <para>Rights. Anyone can <c>List</c>. Depending on Windows, folder paths and connection counts may be given
///   only to administrators (<c>DetailsKnown</c>). <c>Sessions</c> and <c>OpenFiles</c> require running as
///   administrator, otherwise an exception (<c>EOSError</c>) is raised.</para>
///   <para>Connections of this PC to shares on other PCs do not appear. Callable from any thread.</para>
/// </remarks>
unit System.Shares;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TShareKind = (skFolder, skPrinter, skDevice, skIpc);

  /// <summary>One share.</summary>
  TShare = record
    Name: string;
    Remark: string;
    Kind: TShareKind;
    /// <summary>Made by Windows for management (<c>C$</c>, <c>ADMIN$</c>, <c>IPC$</c>).</summary>
    IsSystem: Boolean;
    /// <summary>Whether path and connection count were read. False if not read for lack of rights, and then the empty text and 0 are not values.</summary>
    DetailsKnown: Boolean;
    Path: string;
    /// <summary>Current connection count.</summary>
    CurrentUses: Integer;

    /// <summary>Whether it is invisible in network listings (the name ends with <c>$</c>).</summary>
    function Hidden: Boolean;
  end;

  /// <summary>A connected user.</summary>
  TShareSession = record
    UserName: string;
    /// <summary>Name or address of the connected PC.</summary>
    ComputerName: string;
    OpenFileCount: Integer;
    ConnectedSeconds: Cardinal;
    IdleSeconds: Cardinal;
  end;

  /// <summary>A file opened over the network.</summary>
  TShareFile = record
    Path: string;
    UserName: string;
    /// <summary>Whether opened for writing.</summary>
    ForWriting: Boolean;
    LockCount: Integer;
  end;

  /// <summary>Share query.</summary>
  TShares = class
  public
    class function List: TArray<TShare>; static;
    /// <summary>Connected users. Must run as administrator.</summary>
    class function Sessions: TArray<TShareSession>; static;
    /// <summary>Files opened over the network. Must run as administrator.</summary>
    class function OpenFiles: TArray<TShareFile>; static;
  end;

resourcestring
  SSharesFailed = '공유를 읽지 못했습니다: %s';
  SSharesDenied = '공유에 접속한 사용자와 열린 파일은 관리자로 실행해야 읽을 수 있습니다.';
  SSharesNotRunning = '이 PC 의 파일 공유 서비스(LanmanServer)가 돌지 않아 읽지 못했습니다.';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Winapi.Windows,
  Win32.Foundation,
  Win32.NetworkManagement.NetManagement,
  Win32.Storage.FileSystem;
{$ENDREGION}

const
  { lmerr.h NERR_ServerNotStarted }
  SERVER_NOT_STARTED = 2114;
  READ_ALL = Cardinal(-1);

type
  PShareInfo2 = ^SHARE_INFO_2;
  PShareInfo1 = ^SHARE_INFO_1;
  PSessionInfo1 = ^SESSION_INFO_1;
  PFileInfo3 = ^FILE_INFO_3;

  { 한 번 읽는다 }
  TReadPage = reference to function(out ABuffer: PByte; out ACount, ATotal: Cardinal): Cardinal;
  TReadItem = reference to procedure(AEntry: PByte);

procedure Check(ACode: Cardinal);
begin
  if ACode = ERROR_SUCCESS then
    Exit;
  var Text: string;
  case ACode of
    ERROR_ACCESS_DENIED: Text := SRes(@SSharesDenied);
    SERVER_NOT_STARTED: Text := SRes(@SSharesNotRunning);
  else
    Text := SRes(@SSharesFailed, [SysErrorMessage(Integer(ACode)).Trim + ' (' + ACode.ToString + ')']);
  end;
  var Error := EOSError.Create(Text);
  Error.ErrorCode := ACode;
  raise Error;
end;

{ 더 있으면(ERROR_MORE_DATA) 이어 읽는다. 돌려주는 것은 Windows 의 번호다. }
function ReadPages(ASize: Integer; const APage: TReadPage; const AItem: TReadItem): Cardinal;
begin
  repeat
    var Buffer: PByte := nil;
    var Count: Cardinal := 0;
    var Total: Cardinal := 0;
    Result := APage(Buffer, Count, Total);
    try
      if (Result <> ERROR_SUCCESS) and (Result <> ERROR_MORE_DATA) then
        Exit;
      for var I := 0 to Integer(Count) - 1 do
        AItem(Buffer + I * ASize);
    finally
      if Buffer <> nil then
        NetApiBufferFree(Buffer);
    end;
    { 더 있다면서 아무것도 주지 않으면 끝없이 돈다 }
    if (Result = ERROR_MORE_DATA) and (Count = 0) then
      Exit;
  until Result = ERROR_SUCCESS;
end;

procedure SetKind(var AItem: TShare; AKind: SHARE_TYPE);
begin
  AItem.IsSystem := Cardinal(AKind) and Cardinal(STYPE_SPECIAL) <> 0;
  case Cardinal(AKind) and Cardinal(STYPE_MASK) of
    Cardinal(STYPE_PRINTQ): AItem.Kind := skPrinter;
    Cardinal(STYPE_DEVICE): AItem.Kind := skDevice;
    Cardinal(STYPE_IPC): AItem.Kind := skIpc;
  else
    AItem.Kind := skFolder;
  end;
end;

{$REGION 'TShares'}
function TShare.Hidden: Boolean;
begin
  Result := Name.EndsWith('$');
end;

class function TShares.List: TArray<TShare>;
begin
  var Items: TArray<TShare> := nil;
  var Resume: Cardinal := 0;
  var Code := ReadPages(SizeOf(SHARE_INFO_2),
    function(out ABuffer: PByte; out ACount, ATotal: Cardinal): Cardinal
    begin
      Result := NetShareEnum(nil, 2, @ABuffer, READ_ALL, ACount, ATotal, @Resume);
    end,
    procedure(AEntry: PByte)
    begin
      var Native := PShareInfo2(AEntry);
      var Item := Default(TShare);
      Item.Name := string(Native^.shi2_netname);
      Item.Remark := string(Native^.shi2_remark);
      Item.Path := string(Native^.shi2_path);
      Item.CurrentUses := Native^.shi2_current_uses;
      Item.DetailsKnown := True;
      SetKind(Item, Native^.shi2_type);
      Items := Items + [Item];
    end);

  { 문서에는 관리자여야 한다고 하지만 이 PC 의 것은 누구에게나 주는 Windows 도 있다. 거절하면 이름과 종류만 읽는다. }
  if Code = ERROR_ACCESS_DENIED then
  begin
    Items := nil;
    Resume := 0;
    Code := ReadPages(SizeOf(SHARE_INFO_1),
      function(out ABuffer: PByte; out ACount, ATotal: Cardinal): Cardinal
      begin
        Result := NetShareEnum(nil, 1, @ABuffer, READ_ALL, ACount, ATotal, @Resume);
      end,
      procedure(AEntry: PByte)
      begin
        var Native := PShareInfo1(AEntry);
        var Item := Default(TShare);
        Item.Name := string(Native^.shi1_netname);
        Item.Remark := string(Native^.shi1_remark);
        SetKind(Item, Native^.shi1_type);
        Items := Items + [Item];
      end);
  end;
  Check(Code);
  Result := Items;
end;

class function TShares.Sessions: TArray<TShareSession>;
begin
  var Items: TArray<TShareSession> := nil;
  var Resume: Cardinal := 0;
  Check(ReadPages(SizeOf(SESSION_INFO_1),
    function(out ABuffer: PByte; out ACount, ATotal: Cardinal): Cardinal
    begin
      Result := NetSessionEnum(nil, nil, nil, 1, @ABuffer, READ_ALL, ACount, ATotal, @Resume);
    end,
    procedure(AEntry: PByte)
    begin
      var Native := PSessionInfo1(AEntry);
      var Item: TShareSession;
      Item.UserName := string(Native^.sesi1_username);
      Item.ComputerName := string(Native^.sesi1_cname).TrimLeft(['\']);
      Item.OpenFileCount := Native^.sesi1_num_opens;
      Item.ConnectedSeconds := Native^.sesi1_time;
      Item.IdleSeconds := Native^.sesi1_idle_time;
      Items := Items + [Item];
    end));
  Result := Items;
end;

class function TShares.OpenFiles: TArray<TShareFile>;
begin
  var Items: TArray<TShareFile> := nil;
  var Resume: NativeUInt := 0;
  Check(ReadPages(SizeOf(FILE_INFO_3),
    function(out ABuffer: PByte; out ACount, ATotal: Cardinal): Cardinal
    begin
      Result := NetFileEnum(nil, nil, nil, 3, @ABuffer, READ_ALL, ACount, ATotal, @Resume);
    end,
    procedure(AEntry: PByte)
    begin
      var Native := PFileInfo3(AEntry);
      var Item: TShareFile;
      Item.Path := string(Native^.fi3_pathname);
      Item.UserName := string(Native^.fi3_username);
      Item.ForWriting := Cardinal(Native^.fi3_permissions) and Cardinal(PERM_FILE_WRITE or PERM_FILE_CREATE) <> 0;
      Item.LockCount := Native^.fi3_num_locks;
      Items := Items + [Item];
    end));
  Result := Items;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  SharesResStrings: array[0..2] of TResStringItem;

initialization
  SharesResStrings[0].Res := @SSharesFailed; SharesResStrings[0].Name := 'SSharesFailed';
  SharesResStrings[1].Res := @SSharesDenied; SharesResStrings[1].Name := 'SSharesDenied';
  SharesResStrings[2].Res := @SSharesNotRunning; SharesResStrings[2].Name := 'SSharesNotRunning';
  RegisterLangStrings('System.Shares', SharesResStrings);

finalization
  UnregisterLangStrings(SharesResStrings);

end.
