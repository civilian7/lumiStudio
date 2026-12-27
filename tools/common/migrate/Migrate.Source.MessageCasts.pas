unit Migrate.Source.MessageCasts;

{ SendMessage(Edit1.Handle, WM_SETTEXT, 0, Longint(PChar(S))): a message carries 64 bits, and a cast to 32 cuts an address }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

const
  Functions: array of string = ['SendMessage', 'SendMessageA', 'SendMessageW', 'PostMessage', 'PostMessageA', 'PostMessageW', 'SendNotifyMessage',
    'SendMessageTimeout', 'SendDlgItemMessage', 'PostThreadMessage', 'CallWindowProc', 'DefWindowProc', 'Perform'];

type
  TMessageCastsCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TMessageCastsCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := (if ASource.IsProgram then 0 else ASource.ImplementationToken) to High(Tokens) - 3 do
  begin
    if not Among(Tokens[I].Text, Functions) or not Tokens[I + 1].IsWord('(') or ASource.IsDeclaredByProject(Tokens[I].Text) then
      Continue;
    { an argument that is the cast itself, whole }
    var Last := ASource.Matching(I + 1);
    var At := I + 2;
    while At < Last do
    begin
      if Tokens[At].IsWord('(') or Tokens[At].IsWord('[') then
        At := ASource.Matching(At)
      else if Tokens[At + 1].IsWord('(') and (Tokens[At - 1].IsWord('(') or Tokens[At - 1].IsWord(',')) then
      begin
        var Close := ASource.Matching(At + 1);
        if Tokens[Close + 1].IsWord(',') or Tokens[Close + 1].IsWord(')') then
          if Among(Tokens[At].Text, ['Longint', 'Integer']) then
            ASource.Edit(At, At, 'NativeInt')
          else if Among(Tokens[At].Text, ['Cardinal', 'LongWord', 'DWORD']) then
            ASource.Edit(At, At, 'NativeUInt');
      end;
      Inc(At);
    end;
  end;
end;

initialization
  RegisterSource(smMembers, 190, TMessageCastsCase.Create);
end.
