unit Setup.Texts;

{ What the setup engine says, in Korean and English. No resource strings: one program speaks both, the language is
  chosen when it runs. The wizard's texts are here too, so that a language is added in one place. }

interface

type
  TSetupText = (txSetupTitle, txUninstallTitle, txNoPayload, txDamaged, txLogDamaged, txInUse, txInUseUnknown, txNoSpace,
    txNoRights, txNeedsAdmin, txFailed, txNoDir, txUninstallAsk, txUninstallDone, txUninstallPart,
    txUninstallInUse, txUninstallShortcut, txCannotHold, txInstalling, txUninstalling, txNotStarted,
    txDesktopIcon, txShortcuts, txNotTakenBack);

procedure SetLanguage(const ALanguage: string);
{ 'ko' or 'en' }
function Language: string;
{ the language Windows shows, when it is one of ALanguages; else the first of them }
function WindowsLanguage(const ALanguages: TArray<string>): string;
function SetupText(AText: TSetupText): string;
{ a product's own texts }
function InLanguage(const AKorean, AEnglish: string): string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils;
{$ENDREGION}

type
  TTexts = array[TSetupText] of string;

const
  English: TTexts = (
    '%s Setup',
    'Uninstall %s',
    'This program has nothing to install: what it should install is missing from the file.',
    'The setup file is damaged. Get it again and start it once more.',
    'The list of what was installed is damaged: %s',
    'These programs use files that have to be replaced:'#13#10'%s'#13#10#13#10'Close them and start Setup again. Nothing was changed.',
    'This file is in use and cannot be replaced:'#13#10'%s'#13#10#13#10'Close the program that uses it and start Setup again. Nothing was changed.',
    'Not enough room on drive %s: %s are needed, %s are free. Nothing was changed.',
    'This folder cannot be written to:'#13#10'%s'#13#10#13#10'Nothing was changed.',
    'Administrator rights are needed to install for all users.',
    'The installation failed, and everything is as it was before.'#13#10#13#10'%s',
    'This is not a folder to install to: %s',
    'Remove %s and all of its parts from this computer?',
    '%s was removed from this computer.',
    '%s was removed. Some parts could not be removed; you can delete them yourself.',
    'These programs use files of %s:'#13#10'%s'#13#10#13#10'Close them and uninstall again. Nothing was removed.',
    'Uninstall %s',
    'Setup for %s is running already.',
    'Installing %s %s...',
    'Removing %s...',
    '%s could not be started: %s',
    'Create a &desktop shortcut',
    'Shortcuts:',
    'The installation did not finish, and these files could not be put back yet because a program uses them:'#13#10'%s'#13#10#13#10'Close the program and start Setup again: it goes on from there.');
  Korean: TTexts = (
    '%s 설치',
    '%s 제거',
    '설치할 내용이 이 파일에 없습니다.',
    '설치 파일이 손상되었습니다. 파일을 다시 받아 실행하세요.',
    '설치 기록이 손상되었습니다: %s',
    '바꿀 파일을 다음 프로그램이 사용하고 있습니다.'#13#10'%s'#13#10#13#10'프로그램을 닫고 설치를 다시 실행하세요. 바뀐 것은 없습니다.',
    '파일을 사용 중이라 바꿀 수 없습니다.'#13#10'%s'#13#10#13#10'이 파일을 사용하는 프로그램을 닫고 설치를 다시 실행하세요. 바뀐 것은 없습니다.',
    '%s 드라이브에 공간이 부족합니다. %s가 필요하지만 %s만 남아 있습니다. 바뀐 것은 없습니다.',
    '이 폴더에 쓸 수 없습니다.'#13#10'%s'#13#10#13#10'바뀐 것은 없습니다.',
    '모든 사용자용으로 설치하려면 관리자 권한이 필요합니다.',
    '설치하지 못했습니다. 모두 설치 전 상태로 되돌렸습니다.'#13#10#13#10'%s',
    '설치할 수 있는 폴더가 아닙니다: %s',
    '이 컴퓨터에서 %s 및 모든 구성 요소를 제거할까요?',
    '이 컴퓨터에서 %s 프로그램을 제거했습니다.',
    '%s 프로그램을 제거했습니다. 일부 항목은 제거하지 못했습니다. 직접 삭제하세요.',
    '%s 프로그램의 파일을 다음 프로그램이 사용하고 있습니다.'#13#10'%s'#13#10#13#10'프로그램을 닫고 다시 제거하세요. 제거된 것은 없습니다.',
    '%s 제거',
    '%s 설치가 이미 실행 중입니다.',
    '%s %s 버전을 설치하고 있습니다...',
    '%s 프로그램을 제거하고 있습니다...',
    '%s 파일을 실행하지 못했습니다: %s',
    '바탕 화면에 바로 가기 만들기(&D)',
    '바로 가기:',
    '설치가 끝나지 않았고, 다음 파일은 사용 중이라 아직 되돌리지 못했습니다.'#13#10'%s'#13#10#13#10'파일을 사용하는 프로그램을 닫고 설치를 다시 실행하세요. 이어서 처리합니다.');

var
  IsKorean: Boolean;

procedure SetLanguage(const ALanguage: string);
begin
  { the names of an installer Inno Setup made too }
  IsKorean := SameText(ALanguage, 'ko') or SameText(ALanguage, 'korean');
end;

function Language: string;
begin
  Result := if IsKorean then 'ko' else 'en';
end;

function WindowsLanguage(const ALanguages: TArray<string>): string;
begin
  var Shown := if GetUserDefaultUILanguage and $3FF = LANG_KOREAN then 'ko' else 'en';
  for var Item in ALanguages do
    if SameText(Item, Shown) then
      Exit(Shown);
  Result := if Length(ALanguages) > 0 then ALanguages[0] else 'en';
end;

function SetupText(AText: TSetupText): string;
begin
  Result := if IsKorean then Korean[AText] else English[AText];
end;

function InLanguage(const AKorean, AEnglish: string): string;
begin
  Result := if IsKorean then AKorean else AEnglish;
end;

initialization
  IsKorean := GetUserDefaultUILanguage and $3FF = LANG_KOREAN;
end.
