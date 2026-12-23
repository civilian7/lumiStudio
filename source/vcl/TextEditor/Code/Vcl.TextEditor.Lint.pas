{ 린트(정적 검사)의 <b>계약</b> — 편집기와 규칙 사이에 놓인다.

  주의: <b>여기에는 규칙이 하나도 없다.</b> 마크다운의 「빈 줄 두 개」도, 파스칼의 「쓰지 않는
  유닛」도 이 유닛이 알 바가 아니다. 정하는 것은 <b>주고받는 모양</b>뿐이라, 편집기가 늘 때
  규칙이 딸려 오지 않고 규칙이 늘 때 편집기를 고치지 않는다.

  주의: <b>베이스는 <c>TCodeEditor.OnLint</c>(익명 함수) 하나다.</b> 이 유닛은 그 위에 얹는
  <b>편의 계층</b>이다 — 규칙이 여럿이고 이름·설정이 붙기 시작하면 익명 함수 하나로는
  모자라기 때문이다. <b>순서가 중요하다</b>: 편집기가 이 유닛을 알면 유닛 순환이 되므로,
  아는 쪽은 언제나 <b>이쪽</b>이다.

  주의: <b><c>Run</c> 은 <u>워커 스레드</u>에서 불린다 — VCL 을 만지지 마라.</b> 큰 문서에서
  규칙을 다 돌리면 수십 ms 가 예사이고, 그것을 타자 사이에 메인 스레드에서 하면 <b>글자가
  밀린다</b>. 그래서 넘기는 것은 <c>TArray&lt;string&gt;</c>(그 순간의 사본)이지 편집기가 아니다.

  주의: <b>취소를 받는다</b>(<c>ACancelled</c>). 사람이 계속 치면 앞의 검사는 이미 <b>옛 글</b>을
  보고 있다 — 끝까지 돌려 봐야 버릴 결과다. 규칙이 긴 루프를 돌 때 이따금 물어보면 된다.

  주의: <b><c>Rule</c> 을 쓴다.</b> 같은 심각도라도 <c>MD012</c> 와 <c>MD034</c> 는 다른 문제다 —
  이름이 있어야 「이 규칙만 끄기」·「이 규칙만 모아 보기」가 가능해진다. 이름이 없으면
  사용자가 할 수 있는 일은 <b>린트를 통째로 끄는 것</b>뿐이다. }
unit Vcl.TextEditor.Lint;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.TextEditor.CodeEditor;   { TEditorRange · TEditorMarker · TEditorMarkerSeverity — 마커와 같은 말을 쓴다 }
{$ENDREGION}

type
  /// <summary>린트가 찾아낸 문제 하나.</summary>
  /// <remarks>
  ///   주의: <see cref="TEditorMarker"/> 와 <b>따로 둔다</b>. 마커는 <b>화면에 그릴 것</b>이고
  ///   이것은 <b>검사 결과</b>다 — 결과는 걸러지고 정렬되고 목록에 남지만, 마커는 지금
  ///   보이는 것뿐이다. 하나로 합치면 「규칙 이름」 같은 결과 쪽 사정이 렌더 코드에 스민다.
  /// </remarks>
  TLintIssue = record
    /// <summary>문제가 있는 자리. <b>줄·칸 모두 1부터</b>다(마커와 같은 셈).</summary>
    Range: TEditorRange;
    /// <summary>얼마나 나쁜가 — 물결 밑줄 색과 거터 아이콘이 이것을 따른다.</summary>
    Severity: TEditorMarkerSeverity;
    /// <summary>까닭을 적은 한 문장 — 무엇이 잘못됐고 왜 문제인지.</summary>
    Message: string;
    /// <summary>짧은 이름(「줄 끝 공백」처럼) — <b>자리가 없는 곳</b>은 이것만 쓴다. 비어도 된다.</summary>
    /// <remarks>주의: 줄 끝 인라인 표시가 이것을 쓴다. 한 칸에 몰아 담으면 어느 한쪽이 잘린다.</remarks>
    Title: string;
    /// <summary>규칙 이름(<c>MD012</c> 같은 것). 비어도 되지만 <b>비우지 않는 편이 낫다</b>.</summary>
    Rule: string;
    /// <summary>이 문제를 고치는 방법들(빠른 수정). 비어도 된다 — 범위는 <see cref="Range"/> 와 같은 셈이고 끝 칸은 포함하지 않는다.</summary>
    Fixes: TArray<TEditorMarkerFix>;
  end;

  /// <summary>한 편집기의 린트 규칙 묶음.</summary>
  ILinter = interface
    ['{2C7E5A14-9B36-4D8F-A0E1-6F5B4C3D2E19}']
    /// <summary>이 린터의 이름(로그·설정에 쓴다).</summary>
    function Name: string;
    /// <summary>글을 훑어 문제를 낸다.</summary>
    /// <param name="ALines">검사할 줄들 — 그 순간의 <b>사본</b>이다.</param>
    /// <param name="ACancelled">이따금 물어본다. True 면 <b>바로 돌아온다</b>(결과는 버려진다).</param>
    /// <returns>찾은 문제들. 없으면 빈 배열.</returns>
    /// <remarks>
    ///   주의: <b>워커 스레드에서 불린다 — VCL 을 만지지 마라</b>(유닛 머리말).
    ///   편집기·폼·전역 상태를 읽지 말고 오로지 <paramref name="ALines"/> 만 본다.
    /// </remarks>
    function Run(const ALines: TArray<string>; const ACancelled: TFunc<Boolean>): TArray<TLintIssue>;
  end;

/// <summary>린트 결과를 편집기가 그릴 마커로 옮긴다.</summary>
/// <remarks>주의: 한 곳에만 둔다 — 두 벌이 되면 심각도나 좌표 셈이 언젠가 갈린다.</remarks>
function LintIssuesToMarkers(const AIssues: TArray<TLintIssue>): TArray<TEditorMarker>;

/// <summary>린터를 편집기에 물린다(<c>nil</c> 이면 뗀다).</summary>
/// <param name="AEditor">물릴 편집기.</param>
/// <param name="ALinter">규칙 묶음. <c>nil</c> 이면 린트를 끈다.</param>
/// <remarks>
///   주의: <b>편집기는 이 함수를 모른다</b> — 아는 쪽이 늘 이쪽이라야 유닛이 순환하지 않는다
///   (유닛 머리말).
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
