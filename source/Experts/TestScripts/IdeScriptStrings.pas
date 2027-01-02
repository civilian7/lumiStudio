unit IdeScriptStrings;

{ The texts of the test script window in Korean; the other languages are in lang\<code>.lang beside it. }

interface

resourcestring
  SScriptTitle = '테스트 스크립트';
  SScriptNew = '새 스크립트';
  SScriptForm = '폼';
  SScriptSave = '저장';
  SScriptRun = '스크립트 실행';
  SScriptRunTest = '커서의 테스트 실행';
  SScriptRunAll = '모든 스크립트 실행';
  SScriptStop = '중지';
  SScriptRefresh = '새로 고침';
  SScriptPart = '컴포넌트';
  SScriptPartClass = '클래스';
  SScriptNoProject = '열린 프로젝트가 없습니다.';
  SScriptNoForm = '프로젝트에 폼이 없습니다.';
  SScriptRunning = '실행 중';
  SScriptBroken = '테스트 프로젝트를 빌드하지 못했습니다. 오류 목록을 확인하십시오.';
  SScriptSummary = '통과 %d, 실패 %d (%d ms)';
  SScriptOverwrite = '다른 프로그램이 %s 파일을 바꿨습니다. 덮어쓰시겠습니까?';
  SScriptAskSave = '변경한 내용을 저장하시겠습니까? %s';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

var
  ScriptStringItems: array[0..17] of TResStringItem = (
    (Res: @SScriptTitle; Name: 'SScriptTitle'),
    (Res: @SScriptNew; Name: 'SScriptNew'),
    (Res: @SScriptForm; Name: 'SScriptForm'),
    (Res: @SScriptSave; Name: 'SScriptSave'),
    (Res: @SScriptRun; Name: 'SScriptRun'),
    (Res: @SScriptRunTest; Name: 'SScriptRunTest'),
    (Res: @SScriptRunAll; Name: 'SScriptRunAll'),
    (Res: @SScriptStop; Name: 'SScriptStop'),
    (Res: @SScriptRefresh; Name: 'SScriptRefresh'),
    (Res: @SScriptPart; Name: 'SScriptPart'),
    (Res: @SScriptPartClass; Name: 'SScriptPartClass'),
    (Res: @SScriptNoProject; Name: 'SScriptNoProject'),
    (Res: @SScriptNoForm; Name: 'SScriptNoForm'),
    (Res: @SScriptRunning; Name: 'SScriptRunning'),
    (Res: @SScriptBroken; Name: 'SScriptBroken'),
    (Res: @SScriptSummary; Name: 'SScriptSummary'),
    (Res: @SScriptOverwrite; Name: 'SScriptOverwrite'),
    (Res: @SScriptAskSave; Name: 'SScriptAskSave')
  );

initialization
  RegisterLangStrings('IdeScriptStrings', ScriptStringItems);

finalization
  UnregisterLangStrings(ScriptStringItems);

end.
