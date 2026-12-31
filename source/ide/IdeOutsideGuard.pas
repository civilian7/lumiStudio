unit IdeOutsideGuard;

{ What another program (an AI agent through MCP, a pipe, the local HTTP) may do without the user: the option
  "outsideRights" (Tools > Options > IDE > External Programs and AI). 'ask', as it starts: a commit, a switch of
  branch, an external tool, a package or plugin put in and the user's files deleted wait for a yes. 'allow': they run,
  and Messages says so. The option itself is changed in the dialog only, or a program would allow itself; so is the
  AI assistant's command line, or a program would have the IDE run another. The assistant's input is the user's:
  no program puts text into it. }

interface

{$REGION 'uses'}
uses
  System.Json, Vcl.WinForms;
{$ENDREGION}

const
  OutsideAsk = 'ask';
  OutsideAllow = 'allow';
  { the option's name in options.json }
  OutsideRightsKey = 'outsideRights';
  { the command line the AI assistant's panel runs }
  AssistantCommandKey = 'assistantCommand';

{ AShell's guard for the commands that come from outside (Vcl.Commands' SetOutsideGuard) }
procedure InstallOutsideGuard(AShell: TWinForm);

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.StrUtils, System.Lang, Winapi.Windows, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Commands,
  IdeShell, IdeStrings;
{$ENDREGION}

function ArgText(AArgs: TJsonObject; const AName: string): string;
begin
  Result := if Assigned(AArgs) and AArgs.Contains(AName) then AArgs.S[AName] else '';
end;

{ what the command would do, in the user's words; '': nothing to ask about }
function WorkOf(AShell: TIdeShell; const AId: string; AArgs: TJsonObject): string;
const
  ToolPrefix = 'tools.external.';
  LongestDetail = 300;
begin
  Result := '';
  if SameText(AId, 'git.commit') then
    Result := SRes(@SOutsideCommit, [ArgText(AArgs, 'message')])
  else if SameText(AId, 'git.switch') then
    Result := SRes(@SOutsideSwitch, [ArgText(AArgs, 'branch')])
  else if StartsText(ToolPrefix, AId) then
  begin
    var Index := StrToIntDef(Copy(AId, Length(ToolPrefix) + 1, MaxInt), 0) - 1;
    if (Index >= 0) and (Index <= High(AShell.ExternalTools)) then
      Result := SRes(@SOutsideTool, [AShell.ExternalTools[Index].Title.Replace('&', '')]);
  end
  else if MatchText(AId, ['plugin.load', 'packages.install']) or
    SameText(AId, 'packages.setEnabled') and not SameText(ArgText(AArgs, 'enabled'), 'false') then
    Result := SRes(@SOutsideInstall, [ArgText(AArgs, 'path')])
  { they overwrite files, or drop what the user has not reviewed yet }
  else if SameText(AId, 'review.revert') then
    Result := SRes(@SOutsideReviewRevert, [ArgText(AArgs, 'path')])
  else if SameText(AId, 'review.baseline') then
    Result := SRes(@SOutsideReviewBaseline)
  else if MatchText(AId, ['desktop.delete', 'macros.delete', 'theme.delete']) then
    Result := SRes(@SOutsideDelete, [ArgText(AArgs, 'name')]);
  { (a long message must not push the question off the screen) }
  if Length(Result) > LongestDetail then
    Result := Copy(Result, 1, LongestDetail) + '...';
end;

procedure InstallOutsideGuard(AShell: TWinForm);
begin
  var Shell := TIdeShell(AShell);
  SetOutsideGuard(
    function(AId: string; AArgs: TJsonObject): string
    begin
      Result := '';
      if SameText(AId, 'options.set') and SameText(ArgText(AArgs, 'key'), OutsideRightsKey) then
        Exit('what other programs may do is set by the user, in Tools > Options');
      if SameText(AId, 'options.set') and SameText(ArgText(AArgs, 'key'), AssistantCommandKey) then
        Exit('the AI assistant''s command is set by the user, in Tools > Options');
      { (the variable: the tests, which start the IDE themselves) }
      if StartsText('assistant.send', AId) and (GetEnvironmentVariable('LUMI_ALLOW_OUTSIDE') <> '1') then
        Exit('what goes to the AI assistant is sent by the user, from the IDE''s menus');
      var Work := WorkOf(Shell, AId, AArgs);
      if Work = '' then
        Exit;
      { (the variable: the tests, which start the IDE themselves) }
      if SameText(Shell.Options.OutsideRights, OutsideAllow) or (GetEnvironmentVariable('LUMI_ALLOW_OUTSIDE') = '1') or
        not Vcl.Base.Forms.Application.Unattended and
        (ShowMessageBox(SRes(@SOutsideQuestion) + sLineBreak + sLineBreak + Work, mkConfirmation, [mbnYes, mbnNo]) = IDYES) then
      begin
        Shell.Log(SRes(@SLogOutsideAllowed, [Work]));
        Exit;
      end;
      Shell.Log(SRes(@SLogOutsideRefused, [Work]), okWarning);
      Result := 'the user did not allow it';
    end);
end;

end.
