/// <summary>
///   Common vocabulary shared by several controls and dialogs: the same words are not written in each place.
/// </summary>
/// <remarks>
///   Warning: read with <c>SRes(@SCommonOK)</c>: used directly by name, it is not translated.
///   Warning: no access keys (&amp;) are included: they differ by place. The place that needs one adds it.
///   Warning: a different unit from <c>System.StringsExt</c> (string algorithms).
/// </remarks>
unit System.CommonStrings;

interface

resourcestring
  SCommonOK = '확인';
  SCommonCancel = '취소';
  SCommonClose = '닫기';
  SCommonYes = '예';
  SCommonNo = '아니요';
  SCommonApply = '적용';
  SCommonHelp = '도움말';
  SCommonSave = '저장';
  SCommonOpen = '열기';
  SCommonDelete = '삭제';
  SCommonRename = '이름 바꾸기';
  SCommonCopy = '복사';
  SCommonPaste = '붙여넣기';
  SCommonCut = '잘라내기';
  SCommonUndo = '실행 취소';
  SCommonRedo = '다시 실행';
  SCommonSelectAll = '모두 선택';
  SCommonFind = '찾기';
  SCommonReplace = '바꾸기';
  SCommonSettings = '설정';

implementation

uses
  System.Lang;

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  CommonStringsResStrings: array[0..19] of TResStringItem;

initialization
  CommonStringsResStrings[0].Res := @SCommonOK; CommonStringsResStrings[0].Name := 'SCommonOK';
  CommonStringsResStrings[1].Res := @SCommonCancel; CommonStringsResStrings[1].Name := 'SCommonCancel';
  CommonStringsResStrings[2].Res := @SCommonClose; CommonStringsResStrings[2].Name := 'SCommonClose';
  CommonStringsResStrings[3].Res := @SCommonYes; CommonStringsResStrings[3].Name := 'SCommonYes';
  CommonStringsResStrings[4].Res := @SCommonNo; CommonStringsResStrings[4].Name := 'SCommonNo';
  CommonStringsResStrings[5].Res := @SCommonApply; CommonStringsResStrings[5].Name := 'SCommonApply';
  CommonStringsResStrings[6].Res := @SCommonHelp; CommonStringsResStrings[6].Name := 'SCommonHelp';
  CommonStringsResStrings[7].Res := @SCommonSave; CommonStringsResStrings[7].Name := 'SCommonSave';
  CommonStringsResStrings[8].Res := @SCommonOpen; CommonStringsResStrings[8].Name := 'SCommonOpen';
  CommonStringsResStrings[9].Res := @SCommonDelete; CommonStringsResStrings[9].Name := 'SCommonDelete';
  CommonStringsResStrings[10].Res := @SCommonRename; CommonStringsResStrings[10].Name := 'SCommonRename';
  CommonStringsResStrings[11].Res := @SCommonCopy; CommonStringsResStrings[11].Name := 'SCommonCopy';
  CommonStringsResStrings[12].Res := @SCommonPaste; CommonStringsResStrings[12].Name := 'SCommonPaste';
  CommonStringsResStrings[13].Res := @SCommonCut; CommonStringsResStrings[13].Name := 'SCommonCut';
  CommonStringsResStrings[14].Res := @SCommonUndo; CommonStringsResStrings[14].Name := 'SCommonUndo';
  CommonStringsResStrings[15].Res := @SCommonRedo; CommonStringsResStrings[15].Name := 'SCommonRedo';
  CommonStringsResStrings[16].Res := @SCommonSelectAll; CommonStringsResStrings[16].Name := 'SCommonSelectAll';
  CommonStringsResStrings[17].Res := @SCommonFind; CommonStringsResStrings[17].Name := 'SCommonFind';
  CommonStringsResStrings[18].Res := @SCommonReplace; CommonStringsResStrings[18].Name := 'SCommonReplace';
  CommonStringsResStrings[19].Res := @SCommonSettings; CommonStringsResStrings[19].Name := 'SCommonSettings';
  RegisterLangStrings('System.CommonStrings', CommonStringsResStrings);

finalization
  UnregisterLangStrings(CommonStringsResStrings);

end.
