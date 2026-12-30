/// <summary>
///   Memo that <c>can paint colors separately</c> within a line.
/// </summary>
/// <remarks>
///   Warning: it exists <c>to avoid bringing in a text editor engine</c>. For highlighting with <c>only a rule or
///   two</c>, such as time marks in lyrics, <c>key=value</c> settings or log levels, linking a whole editor and
///   deploying highlighter definition files is not worth it.
///   <para>Here only <see cref="TSyntaxMemo.LineRuns"/> has to be overridden, and editing, selection, caret, IME and
///   undo are those of <c>TMemo</c> as is.</para>
///
///   Warning: <c>splitting tokens is the derived class's job.</c> This unit knows no grammar at all: once it starts to,
///   it ends up making a highlighter definition format, and then it is back to what it was meant to avoid.
/// </remarks>
unit Vcl.Memo.Syntax;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.Memo;
{$ENDREGION}

type
  /// <summary>One <c>differently colored piece</c> within a line.</summary>
  TSyntaxRun = record
    /// <summary>Start column within the line. <c>0-based</c>.</summary>
    Start: Integer;
    /// <summary>Number of characters.</summary>
    Length: Integer;
    /// <summary>Text color of this piece.</summary>
    Color: TColor;
  end;

  TSyntaxRuns = TArray<TSyntaxRun>;

  /// <summary>
  ///   Memo that asks for color pieces per line and paints them as given.
  /// </summary>
  /// <remarks>
  ///   Warning: if <see cref="LineRuns"/> is not overridden, it behaves exactly like <c>TMemo</c>.
  /// </remarks>
  TSyntaxMemo = class(TMemo)
  protected
    /// <summary>
    ///   Returns how to paint this line. <c>An empty array means one color as usual</c>.
    /// </summary>
    /// <param name="ALine">Logical line number (index in <c>Lines</c>).</param>
    /// <param name="AText">Whole text of that line.</param>
    /// <remarks>
    ///   Warning: return it <c>relative to the whole line</c>: this class cuts the pieces split by wrapping itself.
    ///   Warning: return them without overlap, <c>in ascending start column</c>. If they overlap, the later one wins.
    ///   Warning: unpainted places stay in the body color: there is no need to cover everything.
    ///   Warning: it is called <c>while painting</c>. Do not read files or go over the network here.
    /// </remarks>
    function  LineRuns(ALine: Integer; const AText: string): TSyntaxRuns; virtual;

    procedure DrawRowText(const AText: string; AX, AY: Integer; AColor: TColor;
      ALine, AStartCol: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Direct2D;
{$ENDREGION}

{$REGION 'TSyntaxMemo'}

function TSyntaxMemo.LineRuns(ALine: Integer; const AText: string): TSyntaxRuns;
begin
  Result := nil;
end;

procedure TSyntaxMemo.DrawRowText(const AText: string; AX, AY: Integer;
  AColor: TColor; ALine, AStartCol: Integer);
begin
  var LRuns := LineRuns(ALine, Lines[ALine]);

  { 꺼진 메모는 강조를 덮지 않는다 — 나머지만 흐려져 반쯤 켜진 것처럼 보였다. }
  if (System.Length(LRuns) = 0) or not Enabled then
  begin
    inherited DrawRowText(AText, AX, AY, AColor, ALine, AStartCol);
    Exit;
  end;

  {
    주의: <b>바탕을 먼저 한 번에 그린다.</b> 칠하지 않은 자리를 토막마다 계산해 메우면
     경계에서 커닝이 끊겨 글자 사이가 벌어진다 — 온전한 줄을 한 번 그리고, 색이 다른
     토막만 그 위에 덮어쓰는 편이 자리도 정확하고 코드도 짧다.
  }
  inherited DrawRowText(AText, AX, AY, AColor, ALine, AStartCol);

  var LRowLen := System.Length(AText);

  for var LRun in LRuns do
  begin
    {
      줄 전체 기준의 토막을 <b>이 시각행의 창</b>으로 자른다 — 줄바꿈으로 잘린 조각에는
      그 일부만 걸리거나 아예 안 걸릴 수 있다.
    }
    var LFrom := Max(LRun.Start - AStartCol, 0);
    var LTo := Min(LRun.Start + LRun.Length - AStartCol, LRowLen);

    if LTo <= LFrom then
    begin
      Continue;
    end;

    {
      주의: <b>폭은 잘라 재지 않고 <u>줄 앞에서부터</u> 잰다.</b> 조각을 따로 재면 커닝이
       경계에서 끊겨 덮어쓴 글자가 원래 자리에서 1~2px 어긋난다 — 두 번 그린 것이
       그대로 드러난다(선택 배경도 같은 이유로 이렇게 잰다).
    }
    var LX := AX + Round(D2D.TextPrefixWidth(AText, LFrom));

    D2D.DrawText(Copy(AText, LFrom + 1, LTo - LFrom), LX, AY, LRun.Color);
  end;
end;

{$ENDREGION}

end.
