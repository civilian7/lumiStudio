unit Launcher.Texts;

{ What the launcher and the application's update windows say. Korean here, English in Launcher.Texts.en.lang; an
  application's own language file has the last word (Launcher.Texts.<name>=...). Read them with SRes: they follow the
  application's language. }

interface

resourcestring
  SLauncherDownloading = '다운로드 중';
  SLauncherFolderReadOnly = '이 폴더에 설치할 수 없습니다.';
  SLauncherInstallFailed = '설치하지 못했습니다.';
  SLauncherStartFailed = '프로그램을 시작하지 못했습니다.';
  SUpdateChipHint = '새 버전 %s 사용 가능';
  SUpdateNewVersion = '새 버전이 있습니다';
  SUpdateSkipped = '건너뛴 버전입니다';
  SUpdateWhatsNew = '업데이트 내용';
  SUpdateFullNotes = '릴리스 노트 전체 보기';
  SUpdateInstall = '업데이트';
  SUpdateLater = '보류';
  SUpdateSkip = '건너뛰기';
  SUpdateCancel = '취소';
  SUpdateUnpacking = '검증하고 푸는 중…';
  SUpdateDownloading = '%s 다운로드 중… %d%% (%s)';
  SUpdateCloseOthers = '업데이트하려면 실행 중인 다른 창을 모두 닫으십시오.'#10'실행 중: %s';
  SUpdateCheckAgain = '다시 확인';
  SUpdateReady = '%s 업데이트가 준비됐습니다.';
  SUpdateRestartNow = '지금 다시 시작';
  SUpdateOnExit = '종료할 때 적용';
  SUpdateDiscard = '적용 취소';
  SUpdateNotReady = '업데이트를 준비하지 못했습니다.';
  SUpdateLatest = '최신 버전입니다: %s';
  SUpdateCheckFailed = '업데이트를 확인하지 못했습니다.';
  SUpdateDone = '업데이트했습니다: %s → %s';
  SUpdateInUse = '프로그램이 실행 중이어서 %s 업데이트를 적용하지 못했습니다.';
  SUpdateRolledBack = '%s 버전이 시작되지 않아 이전 버전으로 되돌렸습니다.';
  SUpdateNotApplied = '%s 업데이트를 적용하지 못했습니다.';
  SProgramChipMenu = '메뉴';
  SProgramChipNewVersion = '새 버전: v%s';
  STitleLanguage = '언어';
  STitleTheme = '테마';
  STitleFollowWindows = 'Windows 설정에 따름';
  STitleThemeLight = '밝게';
  STitleThemeDark = '어둡게';
  SSponsor = '후원';
  SSponsorHint = '이 프로그램이 도움이 되었다면 후원으로 응원해 주세요 — GitHub Sponsors 를 엽니다';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$embedstr LauncherEnglish 'Launcher.Texts.en.lang'}

var
  LauncherTexts: array[0..36] of TResStringItem;

initialization
  LauncherTexts[0].Res := @SLauncherDownloading; LauncherTexts[0].Name := 'SLauncherDownloading';
  LauncherTexts[1].Res := @SLauncherFolderReadOnly; LauncherTexts[1].Name := 'SLauncherFolderReadOnly';
  LauncherTexts[2].Res := @SLauncherInstallFailed; LauncherTexts[2].Name := 'SLauncherInstallFailed';
  LauncherTexts[3].Res := @SLauncherStartFailed; LauncherTexts[3].Name := 'SLauncherStartFailed';
  LauncherTexts[4].Res := @SUpdateChipHint; LauncherTexts[4].Name := 'SUpdateChipHint';
  LauncherTexts[5].Res := @SUpdateNewVersion; LauncherTexts[5].Name := 'SUpdateNewVersion';
  LauncherTexts[6].Res := @SUpdateSkipped; LauncherTexts[6].Name := 'SUpdateSkipped';
  LauncherTexts[7].Res := @SUpdateWhatsNew; LauncherTexts[7].Name := 'SUpdateWhatsNew';
  LauncherTexts[8].Res := @SUpdateFullNotes; LauncherTexts[8].Name := 'SUpdateFullNotes';
  LauncherTexts[9].Res := @SUpdateInstall; LauncherTexts[9].Name := 'SUpdateInstall';
  LauncherTexts[10].Res := @SUpdateLater; LauncherTexts[10].Name := 'SUpdateLater';
  LauncherTexts[11].Res := @SUpdateSkip; LauncherTexts[11].Name := 'SUpdateSkip';
  LauncherTexts[12].Res := @SUpdateCancel; LauncherTexts[12].Name := 'SUpdateCancel';
  LauncherTexts[13].Res := @SUpdateUnpacking; LauncherTexts[13].Name := 'SUpdateUnpacking';
  LauncherTexts[14].Res := @SUpdateDownloading; LauncherTexts[14].Name := 'SUpdateDownloading';
  LauncherTexts[15].Res := @SUpdateReady; LauncherTexts[15].Name := 'SUpdateReady';
  LauncherTexts[16].Res := @SUpdateRestartNow; LauncherTexts[16].Name := 'SUpdateRestartNow';
  LauncherTexts[17].Res := @SUpdateOnExit; LauncherTexts[17].Name := 'SUpdateOnExit';
  LauncherTexts[18].Res := @SUpdateDiscard; LauncherTexts[18].Name := 'SUpdateDiscard';
  LauncherTexts[19].Res := @SUpdateNotReady; LauncherTexts[19].Name := 'SUpdateNotReady';
  LauncherTexts[20].Res := @SUpdateLatest; LauncherTexts[20].Name := 'SUpdateLatest';
  LauncherTexts[21].Res := @SUpdateCheckFailed; LauncherTexts[21].Name := 'SUpdateCheckFailed';
  LauncherTexts[22].Res := @SUpdateDone; LauncherTexts[22].Name := 'SUpdateDone';
  LauncherTexts[23].Res := @SUpdateInUse; LauncherTexts[23].Name := 'SUpdateInUse';
  LauncherTexts[24].Res := @SUpdateRolledBack; LauncherTexts[24].Name := 'SUpdateRolledBack';
  LauncherTexts[25].Res := @SUpdateNotApplied; LauncherTexts[25].Name := 'SUpdateNotApplied';
  LauncherTexts[26].Res := @SProgramChipMenu; LauncherTexts[26].Name := 'SProgramChipMenu';
  LauncherTexts[27].Res := @SProgramChipNewVersion; LauncherTexts[27].Name := 'SProgramChipNewVersion';
  LauncherTexts[28].Res := @STitleLanguage; LauncherTexts[28].Name := 'STitleLanguage';
  LauncherTexts[29].Res := @STitleTheme; LauncherTexts[29].Name := 'STitleTheme';
  LauncherTexts[30].Res := @STitleFollowWindows; LauncherTexts[30].Name := 'STitleFollowWindows';
  LauncherTexts[31].Res := @STitleThemeLight; LauncherTexts[31].Name := 'STitleThemeLight';
  LauncherTexts[32].Res := @STitleThemeDark; LauncherTexts[32].Name := 'STitleThemeDark';
  LauncherTexts[33].Res := @SSponsor; LauncherTexts[33].Name := 'SSponsor';
  LauncherTexts[34].Res := @SSponsorHint; LauncherTexts[34].Name := 'SSponsorHint';
  LauncherTexts[35].Res := @SUpdateCloseOthers; LauncherTexts[35].Name := 'SUpdateCloseOthers';
  LauncherTexts[36].Res := @SUpdateCheckAgain; LauncherTexts[36].Name := 'SUpdateCheckAgain';
  RegisterLangStrings('Launcher.Texts', LauncherTexts);
  RegisterLangText('en', LauncherEnglish);

finalization
  UnregisterLangStrings(LauncherTexts);

end.
