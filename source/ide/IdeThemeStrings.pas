unit IdeThemeStrings;

{ The theme editor's screen text (as IdeStrings: Korean originals here, English in data\lang\en\ide.lang, read
  through SRes) and the names of the themes' base colors - the other tokens have theirs in Vcl.Themes. }

interface

{$REGION 'uses'}
uses
  Vcl.Themes, System.Lang;
{$ENDREGION}

resourcestring
  SThemeNew = '새로 만들기(&N)...';
  SThemeDuplicate = '복제(&D)...';
  SThemeRename = '이름 바꾸기(&M)...';
  SThemeDelete = '삭제(&L)...';
  SThemeImport = '가져오기(&I)...';
  SThemeExport = '내보내기(&E)...';
  SThemeNewTitle = '새 테마';
  SThemeDuplicateTitle = '테마 복제';
  SThemeRenameTitle = '테마 이름 바꾸기';
  SThemeName = '이름(&A)';
  SThemeBase = '기준(&B)';
  SThemePick = '색 선택(&P)...';
  SThemeReset = '기준 값으로(&R)';
  SThemeUndo = '실행 취소(&U)';
  SThemeRedo = '다시 실행(&Y)';
  SThemeSearch = '색 찾기';
  SThemePreview = '미리 보기';
  SThemeContrast = '대비 4.5:1 미만: %d개';
  SThemeContrastRow = '%s  /  %s';
  SThemeDeleteAsk = '테마를 삭제할까요?  %s';
  SThemeNameEmpty = '이름을 입력하세요.';
  SThemeNameShipped = '기본 테마의 이름입니다: %s';
  SThemeShippedFixed = '기본 테마의 색은 바꿀 수 없습니다: %s';
  SThemeNameInvalid = '파일 이름으로 쓸 수 없는 이름입니다: %s';
  SThemeNameUsed = '같은 이름의 테마가 있습니다: %s';
  SThemeFallback = '테마 %s 대신 %s 테마로 표시합니다: %s';
  SThemeMissing = '파일이 없습니다';
  SThemeProblem = '테마 %s: %s';
  SThemeUnknownColor = '모르는 색 이름: %s';
  SThemeBadColor = '색이 아닌 값: %s = %s';
  SThemeUnknownKey = '모르는 키: %s';
  SThemeBadBase = 'base가 light도 dark도 아닙니다: %s';
  SThemeBadColors = 'colors가 객체가 아닙니다';
  SThemeNotTheme = '테마 파일이 아닙니다: %s';
  SThemeSampleTab = '탭';
  SThemeSampleText = '글자';
  SThemeSampleSecondary = '보조 글자';
  SThemeSampleDisabled = '사용 안 함';
  SThemeSampleItem = '항목 %d';
  SThemeGroupEditor = '코드 편집기';
  SThemeGroupSyntax = '구문 강조';
  SThemeGroupSurface = '배경';
  SThemeGroupText = '글자';
  SThemeGroupBorder = '테두리';
  SThemeGroupAccent = '강조와 상태';
  SThemeGroupButton = '버튼';
  SThemeGroupInput = '입력 상자';
  SThemeGroupTab = '탭';
  SThemeGroupMenu = '메뉴, 상태바, 툴팁';
  SThemeGroupInspector = '오브젝트 인스펙터';
  SThemeGroupGrid = '그리드';
  SThemeGroupNav = '트리와 스크롤바';
  SThemeGroupDiff = '비교';
  SThemeGroupOther = '차트와 패널';
  SThemeColorBg = '창 배경';
  SThemeColorBgSecondary = '보조 배경';
  SThemeColorBgTertiary = '3차 배경';
  SThemeColorBgCard = '카드 배경';
  SThemeColorBgInput = '입력 배경';
  SThemeColorBgDisabled = '사용 안 함 배경';
  SThemeColorPanelBg = '패널 배경';
  SThemeColorSelection = '선택 배경';
  SThemeColorSelectionText = '선택 글자';
  SThemeColorCaptionBg = '제목 표시줄 배경';
  SThemeColorTabBar = '탭 줄 배경';
  SThemeColorTabActive = '활성 탭 배경';
  SThemeColorTabInactive = '비활성 탭 배경';
  SThemeColorTabHover = '탭 호버 배경';
  SThemeColorText = '글자';
  SThemeColorTextSecondary = '보조 글자';
  SThemeColorTextDisabled = '사용 안 함 글자';
  SThemeColorTextInverse = '강조색 위 글자';
  SThemeColorTextLink = '링크';
  SThemeColorBorder = '테두리';
  SThemeColorBorderSubtle = '옅은 테두리';
  SThemeColorBorderStrong = '진한 테두리';
  SThemeColorBorderFocus = '포커스 테두리';
  SThemeColorBorderEmphasis = '강조 테두리';
  SThemeColorAccent = '강조색';
  SThemeColorAccentHover = '강조색 호버';
  SThemeColorAccentPressed = '강조색 눌림';
  SThemeColorAccentSubtle = '옅은 강조색';
  SThemeColorControlBg = '컨트롤 배경';
  SThemeColorControlText = '컨트롤 글자';
  SThemeColorButtonBg = '버튼 배경';
  SThemeColorButtonHover = '버튼 호버 배경';
  SThemeColorButtonPressed = '버튼 눌림 배경';
  SThemeColorButtonPrimary = '기본 버튼 배경';
  SThemeColorStatusSuccess = '성공';
  SThemeColorStatusWarning = '경고';
  SThemeColorStatusDanger = '오류';
  SThemeColorScrollbar = '스크롤바';
  SThemeColorScrollbarHover = '스크롤바 호버';
  SThemeColorSplitter = '스플리터';
  SThemeColorSplitterHover = '스플리터 호버';
  SThemeColorShadow = '그림자';
  SThemeColorWindowBorder = '창 테두리';
  SThemeColorSyntaxKeyword = '예약어';
  SThemeColorSyntaxString = '문자열';
  SThemeColorSyntaxNumber = '숫자';
  SThemeColorSyntaxFunction = '함수';
  SThemeColorSyntaxType = '타입';
  SThemeColorSyntaxOperator = '연산자';
  SThemeColorSyntaxVariable = '변수';
  SThemeColorSyntaxDirective = '지시문';
  SThemeColorContentTitleBg = '제목 바 배경';
  SThemeColorContentTitleFg = '제목 바 글자';

{ a color's name on the screen (its token when it has none) }
function ThemeColorTitle(const AToken: string): string;

implementation

type
  TThemeColorTitle = record
    Token: string;
    Title: PResStringRec;
  end;

const
  ColorTitles: array[0..52] of TThemeColorTitle = (
    (Token: 'bg'; Title: @SThemeColorBg),
    (Token: 'bg.secondary'; Title: @SThemeColorBgSecondary),
    (Token: 'bg.tertiary'; Title: @SThemeColorBgTertiary),
    (Token: 'bg.card'; Title: @SThemeColorBgCard),
    (Token: 'bg.input'; Title: @SThemeColorBgInput),
    (Token: 'bg.disabled'; Title: @SThemeColorBgDisabled),
    (Token: 'panel.bg'; Title: @SThemeColorPanelBg),
    (Token: 'selection'; Title: @SThemeColorSelection),
    (Token: 'selection.text'; Title: @SThemeColorSelectionText),
    (Token: 'caption.bg'; Title: @SThemeColorCaptionBg),
    (Token: 'tab.bar'; Title: @SThemeColorTabBar),
    (Token: 'tab.active'; Title: @SThemeColorTabActive),
    (Token: 'tab.inactive'; Title: @SThemeColorTabInactive),
    (Token: 'tab.hover'; Title: @SThemeColorTabHover),
    (Token: 'text'; Title: @SThemeColorText),
    (Token: 'text.secondary'; Title: @SThemeColorTextSecondary),
    (Token: 'text.disabled'; Title: @SThemeColorTextDisabled),
    (Token: 'text.inverse'; Title: @SThemeColorTextInverse),
    (Token: 'text.link'; Title: @SThemeColorTextLink),
    (Token: 'border'; Title: @SThemeColorBorder),
    (Token: 'border.subtle'; Title: @SThemeColorBorderSubtle),
    (Token: 'border.strong'; Title: @SThemeColorBorderStrong),
    (Token: 'border.focus'; Title: @SThemeColorBorderFocus),
    (Token: 'border.emphasis'; Title: @SThemeColorBorderEmphasis),
    (Token: 'accent'; Title: @SThemeColorAccent),
    (Token: 'accent.hover'; Title: @SThemeColorAccentHover),
    (Token: 'accent.pressed'; Title: @SThemeColorAccentPressed),
    (Token: 'accent.subtle'; Title: @SThemeColorAccentSubtle),
    (Token: 'control.bg'; Title: @SThemeColorControlBg),
    (Token: 'control.text'; Title: @SThemeColorControlText),
    (Token: 'button.bg'; Title: @SThemeColorButtonBg),
    (Token: 'button.hover'; Title: @SThemeColorButtonHover),
    (Token: 'button.pressed'; Title: @SThemeColorButtonPressed),
    (Token: 'button.primary'; Title: @SThemeColorButtonPrimary),
    (Token: 'status.success'; Title: @SThemeColorStatusSuccess),
    (Token: 'status.warning'; Title: @SThemeColorStatusWarning),
    (Token: 'status.danger'; Title: @SThemeColorStatusDanger),
    (Token: 'scrollbar'; Title: @SThemeColorScrollbar),
    (Token: 'scrollbar.hover'; Title: @SThemeColorScrollbarHover),
    (Token: 'splitter'; Title: @SThemeColorSplitter),
    (Token: 'splitter.hover'; Title: @SThemeColorSplitterHover),
    (Token: 'shadow'; Title: @SThemeColorShadow),
    (Token: 'window.border'; Title: @SThemeColorWindowBorder),
    (Token: 'syntax.keyword'; Title: @SThemeColorSyntaxKeyword),
    (Token: 'syntax.string'; Title: @SThemeColorSyntaxString),
    (Token: 'syntax.number'; Title: @SThemeColorSyntaxNumber),
    (Token: 'syntax.function'; Title: @SThemeColorSyntaxFunction),
    (Token: 'syntax.type'; Title: @SThemeColorSyntaxType),
    (Token: 'syntax.operator'; Title: @SThemeColorSyntaxOperator),
    (Token: 'syntax.variable'; Title: @SThemeColorSyntaxVariable),
    (Token: 'syntax.directive'; Title: @SThemeColorSyntaxDirective),
    (Token: 'content.title.bg'; Title: @SThemeColorContentTitleBg),
    (Token: 'content.title.fg'; Title: @SThemeColorContentTitleFg));

var
  ThemeStringItems: array[0..106] of TResStringItem = (
    (Res: @SThemeNew; Name: 'SThemeNew'),
    (Res: @SThemeDuplicate; Name: 'SThemeDuplicate'),
    (Res: @SThemeRename; Name: 'SThemeRename'),
    (Res: @SThemeDelete; Name: 'SThemeDelete'),
    (Res: @SThemeImport; Name: 'SThemeImport'),
    (Res: @SThemeExport; Name: 'SThemeExport'),
    (Res: @SThemeNewTitle; Name: 'SThemeNewTitle'),
    (Res: @SThemeDuplicateTitle; Name: 'SThemeDuplicateTitle'),
    (Res: @SThemeRenameTitle; Name: 'SThemeRenameTitle'),
    (Res: @SThemeName; Name: 'SThemeName'),
    (Res: @SThemeBase; Name: 'SThemeBase'),
    (Res: @SThemePick; Name: 'SThemePick'),
    (Res: @SThemeReset; Name: 'SThemeReset'),
    (Res: @SThemeUndo; Name: 'SThemeUndo'),
    (Res: @SThemeRedo; Name: 'SThemeRedo'),
    (Res: @SThemeSearch; Name: 'SThemeSearch'),
    (Res: @SThemePreview; Name: 'SThemePreview'),
    (Res: @SThemeContrast; Name: 'SThemeContrast'),
    (Res: @SThemeContrastRow; Name: 'SThemeContrastRow'),
    (Res: @SThemeDeleteAsk; Name: 'SThemeDeleteAsk'),
    (Res: @SThemeNameEmpty; Name: 'SThemeNameEmpty'),
    (Res: @SThemeNameShipped; Name: 'SThemeNameShipped'),
    (Res: @SThemeShippedFixed; Name: 'SThemeShippedFixed'),
    (Res: @SThemeNameInvalid; Name: 'SThemeNameInvalid'),
    (Res: @SThemeNameUsed; Name: 'SThemeNameUsed'),
    (Res: @SThemeFallback; Name: 'SThemeFallback'),
    (Res: @SThemeMissing; Name: 'SThemeMissing'),
    (Res: @SThemeProblem; Name: 'SThemeProblem'),
    (Res: @SThemeUnknownColor; Name: 'SThemeUnknownColor'),
    (Res: @SThemeBadColor; Name: 'SThemeBadColor'),
    (Res: @SThemeUnknownKey; Name: 'SThemeUnknownKey'),
    (Res: @SThemeBadBase; Name: 'SThemeBadBase'),
    (Res: @SThemeBadColors; Name: 'SThemeBadColors'),
    (Res: @SThemeNotTheme; Name: 'SThemeNotTheme'),
    (Res: @SThemeSampleTab; Name: 'SThemeSampleTab'),
    (Res: @SThemeSampleText; Name: 'SThemeSampleText'),
    (Res: @SThemeSampleSecondary; Name: 'SThemeSampleSecondary'),
    (Res: @SThemeSampleDisabled; Name: 'SThemeSampleDisabled'),
    (Res: @SThemeSampleItem; Name: 'SThemeSampleItem'),
    (Res: @SThemeGroupEditor; Name: 'SThemeGroupEditor'),
    (Res: @SThemeGroupSyntax; Name: 'SThemeGroupSyntax'),
    (Res: @SThemeGroupSurface; Name: 'SThemeGroupSurface'),
    (Res: @SThemeGroupText; Name: 'SThemeGroupText'),
    (Res: @SThemeGroupBorder; Name: 'SThemeGroupBorder'),
    (Res: @SThemeGroupAccent; Name: 'SThemeGroupAccent'),
    (Res: @SThemeGroupButton; Name: 'SThemeGroupButton'),
    (Res: @SThemeGroupInput; Name: 'SThemeGroupInput'),
    (Res: @SThemeGroupTab; Name: 'SThemeGroupTab'),
    (Res: @SThemeGroupMenu; Name: 'SThemeGroupMenu'),
    (Res: @SThemeGroupInspector; Name: 'SThemeGroupInspector'),
    (Res: @SThemeGroupGrid; Name: 'SThemeGroupGrid'),
    (Res: @SThemeGroupNav; Name: 'SThemeGroupNav'),
    (Res: @SThemeGroupDiff; Name: 'SThemeGroupDiff'),
    (Res: @SThemeGroupOther; Name: 'SThemeGroupOther'),
    (Res: @SThemeColorBg; Name: 'SThemeColorBg'),
    (Res: @SThemeColorBgSecondary; Name: 'SThemeColorBgSecondary'),
    (Res: @SThemeColorBgTertiary; Name: 'SThemeColorBgTertiary'),
    (Res: @SThemeColorBgCard; Name: 'SThemeColorBgCard'),
    (Res: @SThemeColorBgInput; Name: 'SThemeColorBgInput'),
    (Res: @SThemeColorBgDisabled; Name: 'SThemeColorBgDisabled'),
    (Res: @SThemeColorPanelBg; Name: 'SThemeColorPanelBg'),
    (Res: @SThemeColorSelection; Name: 'SThemeColorSelection'),
    (Res: @SThemeColorSelectionText; Name: 'SThemeColorSelectionText'),
    (Res: @SThemeColorCaptionBg; Name: 'SThemeColorCaptionBg'),
    (Res: @SThemeColorTabBar; Name: 'SThemeColorTabBar'),
    (Res: @SThemeColorTabActive; Name: 'SThemeColorTabActive'),
    (Res: @SThemeColorTabInactive; Name: 'SThemeColorTabInactive'),
    (Res: @SThemeColorTabHover; Name: 'SThemeColorTabHover'),
    (Res: @SThemeColorText; Name: 'SThemeColorText'),
    (Res: @SThemeColorTextSecondary; Name: 'SThemeColorTextSecondary'),
    (Res: @SThemeColorTextDisabled; Name: 'SThemeColorTextDisabled'),
    (Res: @SThemeColorTextInverse; Name: 'SThemeColorTextInverse'),
    (Res: @SThemeColorTextLink; Name: 'SThemeColorTextLink'),
    (Res: @SThemeColorBorder; Name: 'SThemeColorBorder'),
    (Res: @SThemeColorBorderSubtle; Name: 'SThemeColorBorderSubtle'),
    (Res: @SThemeColorBorderStrong; Name: 'SThemeColorBorderStrong'),
    (Res: @SThemeColorBorderFocus; Name: 'SThemeColorBorderFocus'),
    (Res: @SThemeColorBorderEmphasis; Name: 'SThemeColorBorderEmphasis'),
    (Res: @SThemeColorAccent; Name: 'SThemeColorAccent'),
    (Res: @SThemeColorAccentHover; Name: 'SThemeColorAccentHover'),
    (Res: @SThemeColorAccentPressed; Name: 'SThemeColorAccentPressed'),
    (Res: @SThemeColorAccentSubtle; Name: 'SThemeColorAccentSubtle'),
    (Res: @SThemeColorControlBg; Name: 'SThemeColorControlBg'),
    (Res: @SThemeColorControlText; Name: 'SThemeColorControlText'),
    (Res: @SThemeColorButtonBg; Name: 'SThemeColorButtonBg'),
    (Res: @SThemeColorButtonHover; Name: 'SThemeColorButtonHover'),
    (Res: @SThemeColorButtonPressed; Name: 'SThemeColorButtonPressed'),
    (Res: @SThemeColorButtonPrimary; Name: 'SThemeColorButtonPrimary'),
    (Res: @SThemeColorStatusSuccess; Name: 'SThemeColorStatusSuccess'),
    (Res: @SThemeColorStatusWarning; Name: 'SThemeColorStatusWarning'),
    (Res: @SThemeColorStatusDanger; Name: 'SThemeColorStatusDanger'),
    (Res: @SThemeColorScrollbar; Name: 'SThemeColorScrollbar'),
    (Res: @SThemeColorScrollbarHover; Name: 'SThemeColorScrollbarHover'),
    (Res: @SThemeColorSplitter; Name: 'SThemeColorSplitter'),
    (Res: @SThemeColorSplitterHover; Name: 'SThemeColorSplitterHover'),
    (Res: @SThemeColorShadow; Name: 'SThemeColorShadow'),
    (Res: @SThemeColorWindowBorder; Name: 'SThemeColorWindowBorder'),
    (Res: @SThemeColorSyntaxKeyword; Name: 'SThemeColorSyntaxKeyword'),
    (Res: @SThemeColorSyntaxString; Name: 'SThemeColorSyntaxString'),
    (Res: @SThemeColorSyntaxNumber; Name: 'SThemeColorSyntaxNumber'),
    (Res: @SThemeColorSyntaxFunction; Name: 'SThemeColorSyntaxFunction'),
    (Res: @SThemeColorSyntaxType; Name: 'SThemeColorSyntaxType'),
    (Res: @SThemeColorSyntaxOperator; Name: 'SThemeColorSyntaxOperator'),
    (Res: @SThemeColorSyntaxVariable; Name: 'SThemeColorSyntaxVariable'),
    (Res: @SThemeColorSyntaxDirective; Name: 'SThemeColorSyntaxDirective'),
    (Res: @SThemeColorContentTitleBg; Name: 'SThemeColorContentTitleBg'),
    (Res: @SThemeColorContentTitleFg; Name: 'SThemeColorContentTitleFg'));

function ThemeColorTitle(const AToken: string): string;
begin
  for var Entry in ColorTitles do
    if Entry.Token = AToken then
      Exit(SRes(Entry.Title));

  Result := ThemeTokenDescription(AToken);
  { what it is, without the note after it }
  var Note := Pos(' — ', Result);
  if Note > 0 then
    Result := Copy(Result, 1, Note - 1);
  if Result = '' then
    Result := AToken;
end;

initialization
  SCRegisterResStrings('IdeThemeStrings', ThemeStringItems);
end.
