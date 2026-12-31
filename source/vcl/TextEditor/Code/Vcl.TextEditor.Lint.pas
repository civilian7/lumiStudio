{ The contract of linting (static checking), placed between the editor and the rules.

  Warning: there is not a single rule here. Neither Markdown's "two blank lines" nor Pascal's "unused unit"
  is this unit's business. It decides only the shape of what is exchanged, so rules do not come along when
  editors are added, and editors are not changed when rules are added.

  Warning: the base is the single <c>TCodeEditor.OnLint</c> (anonymous function). This unit is a
  convenience layer on top of it, because one anonymous function is not enough once there are several rules
  with names and settings. The order matters: if the editor knew this unit the units would become circular,
  so the side that knows is always this one.

  Warning: <c>Run</c> is called on a <u>worker thread</u>: do not touch the VCL. Running all rules on a
  large document routinely takes tens of ms, and doing that on the main thread between keystrokes makes typing
  lag. So what is passed is a <c>TArray&lt;string&gt;</c> (a copy of that moment), not the editor.

  Warning: cancellation is received (<c>ACancelled</c>). If the person keeps typing, the earlier check is
  already looking at old text, and running it to the end gives a result that will be thrown away. A rule
  running a long loop can ask now and then.

  Warning: <c>Rule</c> is used. Even at the same severity, <c>MD012</c> and <c>MD034</c> are different
  problems. A name is what makes "turn off only this rule" and "show only this rule" possible. Without names all
  the user can do is turn linting off entirely. }
unit Vcl.TextEditor.Lint;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.TextEditor.CodeEditor;   { TEditorRange, TEditorMarker, TEditorMarkerSeverity: the same terms as markers are used }
{$ENDREGION}

type
  /// <summary>One problem found by linting.</summary>
  /// <remarks>
  ///   Warning: it is kept separate from <see cref="TEditorMarker"/>. A marker is something to draw on
  ///   screen and this is a check result: results are filtered, sorted and kept in lists, while markers
  ///   are only what is visible now. Merging them would let result concerns such as the "rule name" seep into the
  ///   rendering code.
  /// </remarks>
  TLintIssue = record
    /// <summary>Where the problem is. Lines and columns both start at 1 (counted like markers).</summary>
    Range: TEditorRange;
    /// <summary>How bad it is: the color of the wavy underline and the gutter icon follow this.</summary>
    Severity: TEditorMarkerSeverity;
    /// <summary>One sentence giving the reason: what is wrong and why it is a problem.</summary>
    Message: string;
    /// <summary>Short name (like "trailing whitespace"): places with no room use only this. May be empty.</summary>
    /// <remarks>Warning: the end-of-line inline display uses this. Packing everything into one field would cut off
    ///   one part.</remarks>
    Title: string;
    /// <summary>Rule name (such as <c>MD012</c>). May be empty, but it is better not to leave it empty.</summary>
    Rule: string;
    /// <summary>Ways to fix this problem (quick fixes). May be empty. Ranges are counted as in <see cref="Range"/>, and
    ///   the end column is not included.</summary>
    Fixes: TArray<TEditorMarkerFix>;
  end;

  /// <summary>The set of lint rules of one editor.</summary>
  ILinter = interface
    ['{2C7E5A14-9B36-4D8F-A0E1-6F5B4C3D2E19}']
    /// <summary>The name of this linter (used in logs and settings).</summary>
    function Name: string;
    /// <summary>Scans the text and produces problems.</summary>
    /// <param name="ALines">The lines to check: a copy of that moment.</param>
    /// <param name="ACancelled">Ask it now and then. If True, return at once (the result is discarded).</param>
    /// <returns>The problems found. An empty array if there are none.</returns>
    /// <remarks>
    ///   Warning: it is called on a worker thread: do not touch the VCL (see the unit header).
    ///   Do not read editors, forms or global state; look only at <paramref name="ALines"/>.
    /// </remarks>
    function Run(const ALines: TArray<string>; const ACancelled: TFunc<Boolean>): TArray<TLintIssue>;
  end;

/// <summary>Turns lint results into markers that the editor draws.</summary>
/// <remarks>Warning: kept in one place only. With two copies the severity or coordinate counting would diverge
///   some day.</remarks>
function LintIssuesToMarkers(const AIssues: TArray<TLintIssue>): TArray<TEditorMarker>;

/// <summary>Attaches a linter to the editor (<c>nil</c> detaches it).</summary>
/// <param name="AEditor">The editor to attach to.</param>
/// <param name="ALinter">The rule set. <c>nil</c> turns linting off.</param>
/// <remarks>
///   Warning: the editor does not know this function. The side that knows must always be this one, so that
///   the units do not become circular (see the unit header).
/// </remarks>
procedure AttachLinter(AEditor: TCodeEditor; const ALinter: ILinter);

implementation

function LintIssuesToMarkers(const AIssues: TArray<TLintIssue>): TArray<TEditorMarker>;
begin
  SetLength(Result, Length(AIssues));

  for var I := 0 to High(AIssues) do
  begin
    Result[I].Range := AIssues[I].Range;
    Result[I].Severity := AIssues[I].Severity;
    Result[I].Message := AIssues[I].Message;
    Result[I].Fixes := AIssues[I].Fixes;

    { 주의: 규칙 이름은 <b>짧은 이름 쪽</b>에 붙인다 — 툴팁에서 「무슨 규칙이 걸렸나」를 알 수
      있어야 그 규칙을 끄러 갈 수 있는데, 까닭을 적은 문장 끝에 괄호로 달면 <b>문장이
      길어져</b> 줄 끝 표시에서 제일 먼저 잘리는 것이 정작 규칙 이름이었다.
      주의: <b>규칙이 앞</b>이다(사용자 지시 2026-09-15) — 「MD057 없는 파일」. 괄호로 뒤에 달면
      이름이 길어질수록 규칙이 오른쪽으로 밀려 눈이 찾아가야 한다. }
    if AIssues[I].Title = '' then
    begin
      Result[I].Title := AIssues[I].Rule;
    end
    else
    if AIssues[I].Rule = '' then
    begin
      Result[I].Title := AIssues[I].Title;
    end
    else
    begin
      Result[I].Title := Format('%s %s', [AIssues[I].Rule, AIssues[I].Title]);
    end;
  end;
end;

procedure AttachLinter(AEditor: TCodeEditor; const ALinter: ILinter);
begin
  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  if not Assigned(ALinter) then
  begin
    AEditor.OnLint := nil;

    Exit;
  end;

  { 주의: <b>인터페이스를 클로저가 잡는다</b> — 참조 카운트가 올라가므로 부르는 쪽이 지역 변수로
    만든 린터를 놓아도 살아 있다. 이것이 <c>ILinter</c> 를 클래스가 아니라 인터페이스로 둔
    까닭이다(수명을 부르는 쪽이 지키게 하면 반드시 한 곳을 빠뜨린다). }
  AEditor.OnLint :=
    function(const ALines: TArray<string>; const ACancelled: TFunc<Boolean>): TArray<TEditorMarker>
    begin
      Result := LintIssuesToMarkers(ALinter.Run(ALines, ACancelled));
    end;
end;

end.
