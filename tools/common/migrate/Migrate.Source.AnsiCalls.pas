unit Migrate.Source.AnsiCalls;

{ TextOut(DC, X, Y, PAnsiChar(S), Length(S)): the name without a letter is the W function, which takes no ANSI text. The A
  one is what the call means }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

const
  { those with a text among their parameters and an A function in Winapi.Windows or Winapi.ShellAPI }
  Functions: array of string = ['GetTextExtentPoint32', 'GetTextExtentPoint', 'TextOut', 'ExtTextOut', 'DrawText', 'DrawTextEx', 'OutputDebugString',
    'MessageBox', 'SetWindowText', 'FindWindow', 'FindWindowEx', 'LoadLibrary', 'GetModuleHandle', 'CreateFile', 'DeleteFile', 'CopyFile', 'MoveFile',
    'CreateDirectory', 'RemoveDirectory', 'GetFileAttributes', 'SetFileAttributes', 'CreateMutex', 'CreateEvent', 'RegisterWindowMessage', 'ShellExecute'];

type
  TAnsiCallsCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TAnsiCallsCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := (if ASource.IsProgram then 0 else ASource.ImplementationToken) to High(Tokens) - 3 do
  begin
    if not Among(Tokens[I].Text, Functions) or not Tokens[I + 1].IsWord('(') or ASource.IsDeclaredByProject(Tokens[I].Text) then
      Continue;
    { Canvas.TextOut is another one; Windows.TextOut is not }
    if (I > 0) and Tokens[I - 1].IsWord('.') and not ((I > 1) and Among(Tokens[I - 2].Text, ['Windows', 'ShellAPI'])) then
      Continue;
    { an argument that is PAnsiChar(..) itself, not one inside another call }
    var Last := ASource.Matching(I + 1);
    var At := I + 2;
    while At < Last do
    begin
      if Tokens[At].IsWord('PAnsiChar') and Tokens[At + 1].IsWord('(') and (Tokens[At - 1].IsWord('(') or Tokens[At - 1].IsWord(',')) then
      begin
        ASource.Edit(I, I, Tokens[I].Text + 'A');
        Break;
      end;
      if Tokens[At].IsWord('(') or Tokens[At].IsWord('[') then
        At := ASource.Matching(At);
      Inc(At);
    end;
  end;
end;

initialization
  RegisterSource(smMembers, 170, TAnsiCallsCase.Create);
end.
