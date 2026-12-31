r'''gen-ide-menus: the IDE's main menu and tool bars, as Delphi 13's, from the
table below -> IdeMenus.pas (Korean originals as resourcestrings, the menu
table, command registration) and the English lines of data\lang\en\ide.lang.

  python -I gen-ide-menus.py

Table lines: indent (2 spaces a level) + id | Korean | English | shortcut [| when].
when: the screen's context the command needs (empty: always) - one of CONDITIONS below; the shell
(TIdeShell.ContextOf) says what each means. The menus grey the item, the tool bars the button, and its
key does nothing (it goes on to the control) while it does not hold.
A line '-' is a separator (in TOOLBARS, a '-' button). A line with children is a (sub)menu: its id
names the menu, not a command. Captions mark their access key with & -
Korean ones as (&F) after the word, as Windows' Korean menus do.
'''

import re
from pathlib import Path

MENU = r"""
file|파일(&F)|&File|
  file.new|새로 만들기(&N)|&New|
    file.new.project|프로젝트(&J)...|Pro&ject...|
    -
    file.new.vclApp|VCL 폼 애플리케이션(&V)|Windows &VCL Application|
    file.new.consoleApp|콘솔 애플리케이션(&L)|Conso&le Application|
    file.new.library|DLL(&B)|DLL (Li&brary)|
    file.new.activeX|ActiveX 컨트롤(&X)|Active&X Control|
    file.new.package|패키지(&P)|&Package|
    file.new.unit|유닛(&U)|&Unit||folder
    file.new.form|폼(&F)|&Form||folder
    file.new.frame|프레임(&R)|F&rame||folder
    file.new.dataModule|데이터 모듈(&D)|&Data Module||folder
    file.new.dialog|대화상자(&G)|Dialo&g|
      file.new.dialog.ok|확인/취소 대화상자(&O)|&OK/Cancel Dialog||folder
      file.new.dialog.login|로그인 대화상자(&L)|&Login Dialog||folder
      file.new.dialog.about|정보 상자(&A)|&About Box||folder
      file.new.dialog.dualList|이중 목록 대화상자(&D)|Dual &List Dialog||folder
    file.new.document|문서(&M)...|Docu&ment...||project
    -
    file.new.other|기타(&O)...|&Other...|
  file.open|열기(&O)...|&Open...|Ctrl+O
  file.openProject|프로젝트 열기(&J)...|Open Pro&ject...|Ctrl+F11
  file.openFromVersionControl|버전 관리에서 열기(&V)...|Open From &Version Control...|
  file.reopen|다시 열기(&R)|&Reopen|
    file.reopen.empty|(목록 없음)|(empty)|
  file.openFavorite|즐겨찾기 열기(&F)|Open &Favorite|
    file.openFavorite.properties|속성(&P)...|&Properties...|
  file.tabLists|워크스페이스(&K)|Wor&kspace|
    window.saveFileSet|워크스페이스 저장(&S)...|&Save Workspace...||projectPages
    window.openFileSet|워크스페이스 열기(&O)...|&Open Workspace...||fileSets
    window.deleteFileSet|워크스페이스 삭제(&D)...|&Delete Workspaces...||fileSets
  -
  file.save|저장(&S)|&Save|Ctrl+S|modified
  file.saveAs|다른 이름으로 저장(&A)...|Save &As...||saveable
  file.saveProjectAs|프로젝트를 다른 이름으로 저장(&E)...|Sav&e Project As...||project
  file.saveAll|모두 저장(&L)|Save A&ll|Shift+Ctrl+S|anyModified
  -
  file.close|닫기(&C)|&Close||pages
  file.closeAll|모두 닫기(&Y)|Close All||pagesOrProject
  -
  file.print|인쇄(&P)...|&Print...||code
  -
  file.exit|끝내기(&X)|E&xit|
edit|편집(&E)|&Edit|
  edit.undo|실행 취소(&U)|&Undo|Ctrl+Z|undo
  edit.redo|다시 실행(&R)|&Redo|Shift+Ctrl+Z|redo
  -
  edit.cut|잘라내기(&T)|Cu&t|Ctrl+X|cut
  edit.copy|복사(&C)|&Copy|Ctrl+C|copy
  edit.paste|붙여넣기(&P)|&Paste|Ctrl+V|paste
  edit.delete|삭제(&D)|&Delete|Del|cut
  edit.selectAll|모두 선택(&L)|Se&lect All|Ctrl+A|codeOrDesign
  -
  edit.formatSource|소스 서식 정리(&M)|For&mat Source|Ctrl+D|pascal
  edit.xmlDoc|XML 문서 주석(&X)|&XML Documentation Comment|Ctrl+Alt+D|pascal
  edit.codeAssist|코드 다듬기(&A)|Code &Assist|
    editor.alignLines|줄 맞추기(&A)|&Align Lines||writable
    editor.swapAssignment|대입 뒤집기(&W)|S&wap Assignment||writable
    editor.sortLines|줄 정렬(&S)|&Sort Lines||writable
    editor.joinLines|줄 합치기(&J)|&Join Lines||writable
    -
    editor.copyStringsText|문자열 리터럴의 텍스트 복사(&C)|&Copy Raw Strings||code
    editor.pasteAsStrings|문자열 리터럴로 붙여넣기(&P)|&Paste Strings As||writable
    editor.pasteJsonAsTypes|JSON을 타입으로 붙여넣기(&T)|Paste JSON as &Types||pascal
    editor.copyAsHtml|HTML 로 복사(&H)|Copy as &HTML||code
    -
    editor.insertGuid|GUID 넣기(&G)|Insert &GUID|Shift+Ctrl+G|writable
    editor.insertSqlId|SQL-ID 넣기(&Q)|Insert S&QL ID||writable
  -
  edit.position|위치(&I)|Pos&ition|
    edit.alignToGrid|격자에 맞추기(&G)|Align to &Grid||designSelection
    edit.bringToFront|맨 앞으로(&F)|Bring to &Front||designSelection
    edit.sendToBack|맨 뒤로(&B)|Send to &Back||designSelection
    -
    edit.align|정렬(&A)...|&Align...||designSelection
    edit.size|크기(&S)...|&Size...||designSelection
    edit.scale|배율(&E)...|Scal&e...||design
  edit.flipChildren|자식 뒤집기(&H)|Flip C&hildren|
    edit.flipChildren.all|모두(&A)|&All||design
    edit.flipChildren.selected|선택한 것(&S)|&Selected||designSelection
  edit.tabOrder|탭 순서(&O)...|Tab &Order...||design
  edit.creationOrder|생성 순서(&N)...|Creatio&n Order...||nonVisual
  -
  form.check|폼 검사(&V)|&Verify Form||design
  edit.lockControls|컨트롤 잠그기(&K)|Loc&k Controls||design
search|검색(&S)|&Search|
  search.find|찾기(&F)...|&Find...|Ctrl+F|code
  search.again|다음 찾기(&S)|&Search Again|F3|code
  search.incremental|증분 검색(&N)|I&ncremental Search|Ctrl+E|code
  search.replace|바꾸기(&R)...|&Replace...|Ctrl+R|writable
  -
  search.findInFiles|파일에서 찾기(&I)...|Find &in Files...|Shift+Ctrl+F
  search.advanced|고급 검색(&V)|Ad&vanced Search|
    search.findInForms|폼에서 찾기(&F)...|Find in &Forms...||project
    search.replaceInForms|폼에서 바꾸기(&R)...|&Replace in Forms...||project
    -
    search.structuralSearch|구조 검색(&S)...|&Structural Search...||folder
    search.structuralReplace|구조 바꾸기(&T)...|S&tructural Replace...||folder
  -
  search.goToLine|줄 번호로 이동(&G)...|&Go to Line Number...|Alt+G|code
  search.goToDefinition|정의로 이동(&D)|Go to &Definition||code
  search.goToImplementation|구현으로 이동(&M)|Go to I&mplementation||code
  search.goTo|이동(&O)|G&o To|
    messages.next|다음 메시지(&X)|Ne&xt Message|Alt+F8|messages
    messages.previous|이전 메시지(&V)|Pre&vious Message|Alt+F7|messages
    search.findError|오류 찾기(&E)...|Find &Error...||built
    -
    editor.nextChange|다음 변경 줄(&A)|Next Ch&ange||code
    editor.previousChange|이전 변경 줄(&P)|&Previous Change||code
    -
    editor.goToUses|uses 절로 가기(&U)|Go to &Uses Clause||code
    editor.goToVar|var 절로 가기(&R)|Go to Va&r Section||code
    editor.showInDesigner|디자이너에서 보기(&D)|Show in &Designer||code
  -
  search.findClass|클래스 찾기(&C)...|Find &Class...|Ctrl+Alt+A|folder
  search.findSymbol|기호 찾기(&Y)...|Find S&ymbol...||folder
  search.browseSymbol|기호 탐색(&B)...|&Browse Symbol...||folder
  search.findOriginalSymbol|원래 기호 찾기(&L)|Find Origina&l Symbol||code
  search.references|참조(&E)|R&eferences|
    search.findReferences|참조 찾기(&R)|Find &References|Shift+Ctrl+Enter|code
    search.findLocalReferences|지역 참조 찾기(&L)|Find &Local References|Shift+Ctrl+Alt+Enter|code
    -
    search.callHierarchy|호출 계층(&H)|Call &Hierarchy|Shift+Ctrl+Alt+H|code
    search.typeHierarchy|타입 계층(&T)|&Type Hierarchy||code
view|보기(&V)|&View|
  view.projects|프로젝트(&P)|&Projects|Ctrl+Alt+F11
  view.objectInspector|객체 인스펙터(&O)|&Object Inspector|F11
  view.structure|구조(&S)|&Structure|Shift+Alt+F11
  view.toolPalette|도구 팔레트(&T)|&Tool Palette|Ctrl+Alt+P
  view.componentList|컴포넌트 목록(&N)...|Compo&nent List...||design
  view.messages|메시지(&M)|&Messages|
  -
  view.codeWindows|코드 창(&C)|&Code Windows|
    view.classExplorer|클래스 탐색기(&C)|&Class Explorer|
    view.fileExplorer|파일 탐색기(&I)|F&ile Explorer|
    view.modelView|모델 뷰|Model View|
    view.flowchart|순서도|Flowchart||code
    -
    view.unitDependencies|유닛 의존(&U)|&Unit Dependencies|
    view.codeMetrics|코드 지표(&M)|Code &Metrics|
  view.lists|목록(&L)|&Lists|
    view.toDoList|할 일 목록(&D)|To-&Do List|
    view.bookmarks|북마크(&K)|Boo&kmarks|
    view.findResults|찾기 결과(&R)|Find &Results|
  view.toolWindows|도구 창(&D)|Tool Win&dows|
    view.dataExplorer|데이터 탐색기(&A)|D&ata Explorer|
    view.testExplorer|테스트 탐색기(&X)|Test E&xplorer|
    view.macroLibrary|매크로 라이브러리(&M)|&Macro Library|
    -
    view.gitHistory|Git 기록(&G)|&Git History|
    view.terminal|터미널(&L)|Termina&l|
    view.programRun|실행(&R)|&Run|
    -
    view.assistant|AI 도우미(&I)|A&I Assistant|
    view.reviewChanges|변경 검토(&V)|Re&view Changes|
  view.debugWindows|디버그 창(&B)|De&bug Windows|
    view.debug.breakpoints|중단점(&B)|&Breakpoints|Ctrl+Alt+B
    view.debug.callStack|호출 스택(&C)|&Call Stack|Ctrl+Alt+S
    view.debug.watches|조사식(&W)|&Watches|Ctrl+Alt+W
    view.debug.localVariables|지역 변수(&L)|&Local Variables|Ctrl+Alt+L
    view.debug.threads|스레드(&T)|&Threads|Ctrl+Alt+T
    view.debug.modules|모듈(&M)|&Modules|Ctrl+Alt+M
    view.debug.eventLog|이벤트 로그(&E)|&Event Log|Ctrl+Alt+V
    view.debug.programLog|프로그램 로그(&G)|Program Lo&g|
    view.debug.memoryLeaks|메모리 누수(&K)|Memory Lea&ks|
    view.debug.cpu|CPU 창(&P)|CPU Windows|Ctrl+Alt+C
    view.debug.diagnosticTools|진단 도구(&D)|&Diagnostic Tools|
    view.debug.heapSnapshots|힙 스냅샷(&H)|&Heap Snapshots|
  -
  view.toggleFormUnit|폼/유닛 전환(&G)|To&ggle Form/Unit|F12|codeOrDesign
  view.units|유닛(&U)...|&Units...|Ctrl+F12|project
  view.forms|폼(&F)...|&Forms...|Shift+F12|project
  view.termMarks|용어 교정 표시(&A)|Term M&arks||design
  -
  view.editor|편집기(&E)|&Editor|
    view.zoomIn|확대(&I)|Zoom &In||code
    view.zoomOut|축소(&O)|Zoom &Out||code
    view.zoomReset|원래 크기(&Z)|Reset &Zoom||code
    view.zoomFit|화면에 맞추기(&F)|Zoom to &Fit||code
  view.toolbars|도구 막대(&R)|Toolba&rs|
    view.toolbars.standard|표준(&S)|&Standard|
    view.toolbars.debug|디버그(&D)|&Debug|
    view.toolbars.view|보기(&V)|&View|
    view.toolbars.desktop|레이아웃(&L)|&Layout|
    -
    view.toolbars.captions|캡션 보이기(&A)|Show C&aptions|
    view.toolbars.customize|사용자 지정(&C)...|&Customize...|
  view.zenMode|Zen 모드(&Z)|&Zen Mode|Shift+Alt+Z
  view.desktops|레이아웃(&K)|La&youts|
    view.desktops.default|기본 레이아웃(&D)|&Default Layout|
    view.desktops.debug|디버그 레이아웃(&B)|De&bug Layout|
    view.desktops.inspector|인스펙터 레이아웃(&I)|&Inspector Layout|
    view.desktops.save|레이아웃 저장(&S)...|&Save Layout...|
    view.desktops.delete|레이아웃 삭제(&L)...|De&lete Layouts...|
    view.desktops.startup|시작할 때 쓸 레이아웃(&T)...|Layout at S&tartup...|
    view.desktops.setDebug|디버깅할 때 쓸 레이아웃(&G)...|Layout while Debu&gging...|
  -
  view.welcomePage|시작 페이지(&W)|&Welcome Page|
refactor|리팩터링(&O)|Refact&or|
  refactor.rename|이름 바꾸기(&R)...|&Rename...|Shift+Ctrl+E|writable
  refactor.renameUnit|유닛 이름 바꾸기(&T)...|Rename Uni&t...||writable
  refactor.move|옮기기(&O)...|M&ove...||writable
  -
  refactor.declare|선언(&D)|&Declare|
    refactor.declareVariable|변수 선언(&V)...|Declare &Variable...|Shift+Ctrl+V|writable
    refactor.declareField|필드 선언(&F)...|Declare &Field...|Shift+Ctrl+D|writable
    -
    refactor.introduceVariable|변수 도입(&T)...|Introduce Varia&ble...||writable
    refactor.introduceField|필드 도입(&L)...|Introduce Fie&ld...||writable
    -
    refactor.inlineVariable|변수 인라인(&I)...|&Inline Variable...||writable
  refactor.extract|추출(&X)|E&xtract|
    refactor.extractMethod|메서드 추출(&M)...|Extract &Method...|Shift+Ctrl+M|writable
    refactor.extractConstant|상수 추출(&O)...|Extract C&onstant...||writable
    refactor.extractResourceString|리소스 문자열 추출(&S)...|Extract Resource &String...|Shift+Ctrl+L|writable
    editor.extractAllStrings|모든 문자열 추출(&A)...|Extract &All Strings...||writable
  refactor.signature|시그니처(&G)|Si&gnature|
    refactor.changeParams|매개변수 변경(&P)...|Change &Params...||writable
    refactor.constParameters|const 매개변수(&A)...|Const Par&ameters...||writable
    -
    refactor.encapsulateField|필드 캡슐화(&E)...|Encapsulate Fi&eld...||writable
    -
    refactor.safeDelete|안전 삭제(&D)...|Safe &Delete...||writable
  refactor.convert|코드 변환(&C)|&Convert Code|
    refactor.convertToFormat|Format 으로 바꾸기(&M)...|Convert to For&mat...||writable
    refactor.completeCase|Case 완성(&C)...|Complete &Case...||writable
    refactor.removeWith|With 제거(&W)...|Remove &With...||writable
    -
    refactor.syncEdit|동기 편집(&Y)|S&ync Edit|Shift+Ctrl+J|writable
  refactor.hierarchy|클래스 계층(&H)|Class &Hierarchy|
    refactor.pullMembersUp|멤버를 위로 올리기(&U)...|Pull Members &Up...||writable
    refactor.pushMembersDown|멤버를 아래로 내리기(&N)...|Push Members Dow&n...||writable
    -
    refactor.extractSuperclass|상위 클래스 추출(&E)...|&Extract Superclass...||writable
    refactor.extractInterface|인터페이스 추출(&X)...|E&xtract Interface...||writable
  -
  refactor.cleanUses|uses 정리(&U)...|Clean &Uses...||writable
  refactor.findUnit|유닛 찾기(&A)...|Find Unit...|Shift+Ctrl+A|code
  refactor.useUnit|유닛 사용(&E)...|Us&e Unit...|Alt+F11|code
project|프로젝트(&P)|&Project|
  project.add|프로젝트에 추가(&A)...|&Add to Project...|Shift+F11|project
  project.addMissing|누락된 유닛 추가(&F)...|&Find Missing Units...||project
  project.remove|프로젝트에서 제거(&R)...|&Remove from Project...||removable
  project.removeUnused|사용하지 않는 유닛 제거(&W)...|Remove Unused Units (&W)...||project
  project.libraryInterface|라이브러리 인터페이스 만들기(&Y)...|Librar&y Interface...||project
  project.viewSource|소스 보기(&V)|&View Source||project
  -
  project.groupMenu|프로젝트 그룹(&J)|Pro&ject Group|
    project.addNewProject|새 프로젝트 추가(&N)...|Add &New Project...|
    project.group.add|기존 프로젝트 추가(&X)...|Add E&xisting Project...||project
    project.group.open|프로젝트 그룹 열기(&O)...|&Open Project Group...|
    -
    project.group.activate|활성화(&T)|Ac&tivate||activatable
    project.dependencies|종속성(&E)...|D&ependencies...||group
    -
    project.compileAll|모든 프로젝트 컴파일(&M)|Co&mpile All Projects||groupIdle
    project.buildAll|모든 프로젝트 빌드(&U)|B&uild All Projects||groupIdle
  -
  project.compile|컴파일(&C)|&Compile|Ctrl+F9|idle
  project.build|빌드(&B)|&Build|Shift+F9|idle
  project.syntaxCheck|구문 검사(&S)|&Syntax Check||project
  project.clean|정리(&N)|Clea&n||idle
  -
  project.information|정보(&I)|&Information||project
  project.peInfo|PE 정보(&P)|&PE Information||built
  project.runtimeDependencies|런타임 종속성(&U)...|R&untime Dependencies...||built
  project.maintenance|유지 관리(&M)|&Maintenance|
    project.formatSources|소스 서식 정리(&F)|&Format Project Sources||project
    project.checkSpelling|맞춤법 검사(&K)|Chec&k Spelling||project
    -
    project.clearUnitCache|유닛 캐시 지우기(&H)|Clear Unit Cac&he||project
    project.archive|압축 백업(&Z)|Archive Project (&Z)||gitProject
  -
  project.resources|리소스와 이미지(&G)...|Resources and Ima&ges...||project
  project.languages|언어(&L)|&Languages|
    project.languages.add|추가(&A)...|&Add...||project
    project.languages.remove|제거(&R)...|&Remove...||languages
    project.languages.update|언어 파일 갱신(&U)|&Update Language Files||languages
  project.deployment|배포(&D)|&Deployment||idle
  project.installer|설치 스크립트(&T)|Ins&taller Script|
    project.installer.edit|스크립트 편집(&E)|&Edit Script||project
    project.installer.custom|사용자 지정 스크립트 편집(&U)|Edit C&ustom Script||customInstaller
    project.installer.check|구문 검사(&S)|Check &Syntax||project
  project.manual|매뉴얼(&H)|Manual (&H)|
    project.manual.generate|만들기(&G)|&Generate||project
    project.manual.check|검사(&C)|&Check||project
    project.manual.edit|현재 폼의 설명 편집(&E)|&Edit Text of Current Form||projectForm
  project.addToRepository|저장소에 추가(&E)...|Add to R&epository...||formShown
  project.saveAsTemplate|프로젝트 템플릿 만들기(&K)...|Ma&ke Project Template...||project
  -
  project.options|옵션(&O)...|&Options...|Shift+Ctrl+F11|project
run|실행(&R)|&Run|
  run.run|실행(&R)|&Run|F9|runnable
  run.withoutDebugging|디버깅 없이 실행(&D)|Run Without &Debugging|Shift+Ctrl+F9|idle
  -
  run.tests|테스트(&E)|T&ests|
    run.runTests|테스트 실행(&E)|Run T&ests|Ctrl+Alt+F9|idle
    run.testAtCursor|커서의 테스트 실행(&C)|Run Test at &Cursor|Ctrl+Alt+F10|idle
    run.failedTests|실패한 테스트 실행(&F)|Run &Failed Tests|Ctrl+Alt+F7|idle
    run.repeatTests|마지막 테스트 다시 실행(&R)|&Repeat Last Tests|Ctrl+Alt+F8|idle
    run.stopTests|테스트 중지(&S)|&Stop Tests||project
    -
    run.debugTests|테스트 디버그(&G)|Debu&g Tests||idle
    run.debugTestAtCursor|커서의 테스트 디버그(&D)|&Debug Test at Cursor||idle
    -
    run.goToTest|테스트로 이동/만들기(&T)|Go to or Make &Test|Ctrl+Alt+F6|code
  run.profile|프로파일러로 실행(&F)|Run with Pro&filer||idle
  -
  run.attach|프로세스에 연결(&A)...|&Attach to Process...||notDebugging
  run.detach|프로그램에서 분리(&H)|Detac&h From Program||debugging
  -
  run.stepOver|한 줄씩 실행(&S)|&Step Over|F8|runnable
  run.traceInto|안으로 들어가기(&T)|&Trace Into|F7|runnable
  run.traceToNextLine|다음 소스 줄까지(&N)|Trace to &Next Source Line|Shift+F7|runnable
  run.toCursor|커서까지 실행(&C)|Run to &Cursor|F4|runnable
  run.untilReturn|반환할 때까지 실행(&U)|Run &Until Return|Shift+F8|paused
  run.showExecutionPoint|실행 지점 보기(&X)|Show E&xecution Point||paused
  -
  run.pause|일시 정지(&M)|Progra&m Pause||running
  run.reset|프로그램 재설정(&O)|Pr&ogram Reset|Ctrl+F2|stoppable
  -
  run.inspect|검사(&I)...|&Inspect...|Alt+F5|paused
  run.evaluate|평가/수정(&V)...|E&valuate/Modify...|Ctrl+F7|paused
  run.addWatch|조사식 추가(&W)...|Add &Watch...|Ctrl+F5
  -
  run.addBreakpoint|중단점 추가(&B)|Add &Breakpoint|
    run.addBreakpoint.source|소스 중단점(&S)...|&Source Breakpoint...|
    run.addBreakpoint.address|주소 중단점(&A)...|&Address Breakpoint...||debugging
    run.addBreakpoint.data|데이터 중단점(&D)...|&Data Breakpoint...||paused
    run.addBreakpoint.module|모듈 로드 중단점(&M)...|&Module Load Breakpoint...|
  run.toggleBreakpoint|중단점 켜기/끄기(&L)|Togg&le Breakpoint|F5|code
component|컴포넌트(&C)|&Component|
  component.new|새 컴포넌트(&N)...|&New Component...|
  component.install|컴포넌트 설치(&I)...|&Install Component...|
  component.import|컴포넌트 가져오기(&M)...|I&mport Component...|
  component.createTemplate|컴포넌트 템플릿 만들기(&T)...|Create Component &Template...||designSelection
  -
  component.installPackages|패키지 설치(&P)...|Install &Packages...|
  component.packageEditor|패키지 편집기(&E)...|Package &Editor...||package
tools|도구(&T)|&Tools|
  tools.options|옵션(&O)...|&Options...|
  -
  tools.repository|저장소(&Y)...|Repositor&y...|
  tools.templateLibraries|템플릿 라이브러리(&T)...|&Template Libraries...|
  tools.themeEditor|테마 편집기(&H)...|T&heme Editor...|
  tools.iconExplorer|아이콘 탐색기(&X)...|Icon E&xplorer...|
  tools.languageEditor|언어 편집기(&L)...|&Language Editor...|
  tools.dictionary|용어와 문구 사전(&G)...|&Glossary and Phrases...|
  tools.terms|용어 교정(&M)|Correct Ter&ms|
    tools.terms.file|이 파일(&F)|This &File||file
    tools.terms.project|프로젝트(&P)|&Project||project
    tools.terms.group|프로젝트 그룹(&G)|Project &Group||group
  -
  tools.compareFiles|파일 비교(&F)|Compare &Files|
    file.compare|디스크 파일과 비교(&K)|Compare with Dis&k||code
    file.compareWith|다른 파일과 비교(&W)...|Compare &With...||file
  tools.apiClient|API 클라이언트(&I)|AP&I Client|
    tools.apiClient.show|열기(&S)|&Show|
    -
    tools.apiClient.new|새 컬렉션(&N)|&New Collection|
    tools.apiClient.open|컬렉션 열기(&O)...|&Open Collection...|
    tools.apiClient.importFile|Postman·OpenAPI 파일 가져오기(&P)...|Import &Postman or OpenAPI File...|
    tools.apiClient.importCurl|클립보드의 curl 가져오기(&C)|Import &curl from Clipboard|
    -
    tools.apiClient.environments|환경 편집(&E)|Edit &Environments|
    tools.apiClient.run|선택한 폴더 실행(&R)|&Run Selected Folder|
  tools.serviceRoutes|서비스 경로(&V)|Ser&vice Routes||folder
  -
  tools.settings|설정 옮기기(&S)|&Settings Transfer|
    tools.importDelphiSettings|델파이 설정 가져오기(&D)...|Import &Delphi Settings...|
    -
    options.export|설정 내보내기(&X)...|E&xport Settings...|
    options.import|설정 가져오기(&I)...|&Import Settings...|
  -
  tools.configureTools|도구 구성(&C)...|&Configure Tools...|
  -
  tools.restartElevated|관리자 권한으로 다시 시작(&A)|Restart as &Administrator||notElevated
window|창(&W)|&Window|
  view.newEditWindow|새 편집 창(&E)|New &Edit Window||code
  -
  window.next|다음 창(&N)|&Next Window|Alt+End|windows
  window.list|창 목록(&L)...|Window &List...|Alt+0|pages
help|도움말(&H)|&Help|
  help.documents|도움말(&H)|lumiStudio &Help|
  -
  help.whatsNew|새 기능(&W)|&What's New|
  -
  help.checkUpdates|업데이트 확인(&U)...|Check for &Updates...|
  help.about|정보(&A)...|&About...|
"""

# Commands with no menu item: what the Options dialogs hold is set there, not again in the menus (the user's rule).
# They stay commands - a key can run them, the open API reaches them; the Options pages take their captions. Same
# line format, no indent.
COMMANDS = r"""
tools.editorOptions|편집기 옵션...|Editor Options...|
tools.debuggerOptions|디버거 옵션...|Debugger Options...|
tools.formatterOptions|포맷터 옵션...|Formatter Options...|
tools.language.korean|한국어|Korean|
tools.language.english|English|English|
tools.keymap.default|기본(델파이)|Default (Delphi)|
tools.keymap.visualStudio|Visual Studio|Visual Studio|
view.wordWrap|자동 줄 바꿈|Word Wrap|
view.minimap|미니맵|Minimap|
view.minimapLarge|큰 미니맵|Large Minimap|
view.stickyScroll|고정 스크롤|Sticky Scroll|
view.codeLens|코드 렌즈|Code Lens|
view.parameterNames|매개변수 이름 힌트|Parameter Name Hints|
help.contents|커서 위치 도움말|Help at the Caret|F1
help.bugReport|버그 보고서 만들기|Create Bug Report|
view.markdownPreview|Markdown 미리 보기|Markdown Preview||markdown
markdown.bold|굵게|Bold|Ctrl+B|markdownSource
markdown.italic|기울임꼴|Italic|Ctrl+I|markdownSource
markdown.strikethrough|취소선|Strikethrough||markdownSource
markdown.code|코드|Code||markdownSource
markdown.heading1|제목 1|Heading 1||markdownSource
markdown.heading2|제목 2|Heading 2||markdownSource
markdown.heading3|제목 3|Heading 3||markdownSource
markdown.list|글머리 기호 목록|Bulleted List||markdownSource
markdown.numberedList|번호 매기기 목록|Numbered List||markdownSource
markdown.taskList|작업 목록|Task List||markdownSource
markdown.quote|인용|Quote||markdownSource
markdown.link|링크|Link||markdownSource
markdown.image|이미지|Image||markdownSource
markdown.codeBlock|코드 블록|Code Block||markdownSource
markdown.table|표|Table||markdownSource
markdown.rule|가로줄|Horizontal Rule||markdownSource
run.parameters|매개변수...|Parameters...||project
"""
# the contexts a command can need (the when column); the shell answers each (TIdeShell.ContextOf)
CONDITIONS = {
    'pages': 'a tab open',
    'windows': 'more than one tab or edit window open',
    'projectPages': 'a tab open, in a project',
    'fileSets': 'the project has file sets saved',
    'pagesOrProject': 'a tab or a project open',
    'file': 'a unit or a form in front',
    'saveable': 'a unit, a form or the API client in front',
    'folder': 'a project (or a folder) open',
    'modified': 'the file in front changed',
    'code': 'a code editor in front (not its form)',
    'writable': 'a code editor in front that can be changed',
    'pascal': 'a Pascal source in front that can be changed',
    'markdown': 'a Markdown file in front',
    'markdownSource': 'a Markdown file in front, its text shown and not its preview',
    'nonVisual': 'a form designer in front, components on it that do not show',
    'design': 'a form designer in front',
    'formShown': 'a form or its unit in front',
    'projectForm': 'a project open, a form or its unit in front',
    'languages': 'a project with languages open',
    'designSelection': 'a form designer in front, a component chosen',
    'codeOrDesign': 'a code editor or a form designer in front',
    'undo': 'the editor or designer in front can undo',
    'redo': 'the editor or designer in front can redo',
    'cut': 'a selection that can be taken out (code or components)',
    'copy': 'a selection (code or components)',
    'paste': 'a place to paste into (a writable editor or a designer)',
    'project': 'a project open',
    'group': 'a project group open',
    'idle': 'a project open, nothing running (no debugging, no program)',
    'built': 'the project has a program on disk',
    'anyModified': 'a file, a form or an API collection changed',
    'activatable': 'a project of the group or a configuration chosen in the project tree, not the active one',
    'removable': 'a project or a file of one chosen in the project tree, or nothing chosen there',
    'notElevated': 'the IDE runs without administrator rights',
    'package': 'the project, or the file in front, is a package (.fpk)',
    'customInstaller': 'a project open whose installer takes installer.custom.iss',
    'gitProject': 'a project open, in a git repository',
    'groupIdle': 'a project group open, nothing running',
    'runnable': 'a project open and nothing running, or the debugger paused (continue)',
    'notDebugging': 'no debugging',
    'debugging': 'a debugging session',
    'running': 'a debugging session, its program running (not paused)',
    'paused': 'a debugging session, its program paused',
    'stoppable': 'a debugging session or a program run without it',
    'messages': 'the error list has rows',
}

TOOLBARS = r"""
standard|file.new.other:file-new|file.open:file-open|file.openProject:folder-open|-|file.save:file-save|file.saveAll:save-all|-|project.add:add|project.remove:trash
view|view.units:code|view.forms:layout|view.toggleFormUnit:tab-next|-|file.new.form:file-template
debug|run.run:play|run.withoutDebugging:play-all|-|run.pause:pause|run.reset:stop|-|run.traceInto:arrow-down|run.stepOver:next|-|view.terminal:terminal
desktop|view.desktops.default:layout|view.desktops.debug:bug|view.desktops.save:file-saveas
align|designer.align.lefts:align-left|designer.align.centers:align-center-h|designer.align.rights:align-right|-|designer.align.tops:align-top|designer.align.middles:align-center-v|designer.align.bottoms:align-bottom|-|designer.align.centerAcross:center-horizontal|designer.align.centerDown:center-vertical|-|designer.align.spaceAcross:align-distribute|designer.align.spaceDown:align-distribute
"""

# the icons beside the menu items (a name of Vcl.Svg's registry; main() checks each): the tool bars' own buttons keep theirs
MENU_ICONS = {
    'file.new.project': 'folder-new', 'file.new.document': 'file-new', 'file.new.vclApp': 'layout', 'file.new.consoleApp': 'terminal', 'file.new.library': 'project-library', 'file.new.activeX': 'project-activex', 'file.new.package': 'plugin', 'file.new.unit': 'file-new',
    'file.new.form': 'file-template', 'file.new.frame': 'rect', 'file.new.dataModule': 'database', 'file.new.dialog': 'layout', 'file.new.other': 'file-new',
    'file.openFromVersionControl': 'commit', 'file.openFavorite.properties': 'settings',
    'file.save': 'file-save', 'file.saveAs': 'file-saveas', 'file.saveProjectAs': 'file-saveas', 'file.saveAll': 'save-all',
    'file.close': 'close', 'file.closeAll': 'close-all', 'file.compare': 'diff', 'file.compareWith': 'diff',
    'file.print': 'printer', 'file.exit': 'window-close',
    'edit.undo': 'edit-undo', 'edit.redo': 'edit-redo', 'edit.cut': 'edit-cut', 'edit.copy': 'edit-copy',
    'edit.paste': 'edit-paste', 'edit.delete': 'trash', 'edit.selectAll': 'select-all', 'edit.formatSource': 'format',
    'edit.xmlDoc': 'comment', 'editor.alignLines': 'align-justify', 'editor.sortLines': 'sort', 'editor.joinLines': 'link',
    'editor.copyAsHtml': 'code', 'editor.insertGuid': 'key', 'editor.insertSqlId': 'key', 'editor.pasteAsStrings': 'quote', 'editor.pasteJsonAsTypes': 'code',
    'editor.showInDesigner': 'layout', 'editor.copyStringsText': 'quote',
    'edit.alignToGrid': 'grid', 'edit.bringToFront': 'arrow-up', 'edit.sendToBack': 'arrow-down', 'edit.align': 'align-left',
    'edit.size': 'same-width', 'edit.scale': 'zoom-actual', 'edit.tabOrder': 'tab-next', 'edit.creationOrder': 'list-ordered',
    'form.check': 'check', 'edit.lockControls': 'lock',
    'search.find': 'search', 'search.again': 'refresh', 'search.incremental': 'search', 'search.replace': 'replace',
    'search.findInFiles': 'file-search', 'search.findInForms': 'file-search', 'search.replaceInForms': 'replace-all',
    'search.structuralSearch': 'filter', 'search.structuralReplace': 'replace-all', 'search.goToLine': 'goto-line',
    'search.goToDefinition': 'link', 'search.goToImplementation': 'code', 'messages.next': 'chevron-down',
    'messages.previous': 'chevron-up', 'search.findError': 'msg-error', 'editor.nextChange': 'arrow-down',
    'editor.previousChange': 'arrow-up', 'editor.goToUses': 'list-bullet', 'editor.goToVar': 'field-label',
    'search.findClass': 'search', 'search.findSymbol': 'search', 'search.browseSymbol': 'book',
    'search.findOriginalSymbol': 'link', 'search.findReferences': 'link', 'search.findLocalReferences': 'link',
    'search.callHierarchy': 'sequence', 'search.typeHierarchy': 'tree',
    'view.projects': 'folder', 'view.objectInspector': 'view', 'view.structure': 'tree', 'view.toolPalette': 'sidebar',
    'view.componentList': 'list-bullet', 'view.messages': 'message', 'view.classExplorer': 'procedure',
    'view.fileExplorer': 'folder-open', 'view.modelView': 'erd', 'view.flowchart': 'flowchart', 'view.unitDependencies': 'flowchart',
    'view.codeMetrics': 'chart', 'view.toDoList': 'check-outline', 'view.bookmarks': 'bookmark', 'view.findResults': 'search',
    'view.dataExplorer': 'database', 'view.testExplorer': 'check', 'view.macroLibrary': 'record', 'view.gitHistory': 'history',
    'view.programRun': 'play', 'view.assistant': 'sparkles', 'view.reviewChanges': 'diff', 'view.debug.breakpoints': 'record', 'view.debug.callStack': 'sequence',
    'view.debug.watches': 'eye', 'view.debug.localVariables': 'field-label', 'view.debug.threads': 'users',
    'view.debug.modules': 'plugin', 'view.debug.eventLog': 'history', 'view.debug.programLog': 'terminal',
    'view.debug.memoryLeaks': 'alert', 'view.debug.cpu': 'chart-outline', 'view.debug.diagnosticTools': 'chart',
    'view.debug.heapSnapshots': 'database', 'view.zoomIn': 'zoom-in', 'view.zoomOut': 'zoom-out', 'view.zoomReset': 'zoom-actual',
    'view.zoomFit': 'expand', 'view.toolbars.customize': 'settings', 'view.zenMode': 'expand', 'view.desktops.inspector': 'layout',
    'view.desktops.delete': 'trash', 'view.desktops.startup': 'home', 'view.desktops.setDebug': 'bug', 'view.welcomePage': 'home',
    'refactor.rename': 'pen', 'refactor.renameUnit': 'pen', 'refactor.move': 'next', 'refactor.declareVariable': 'add',
    'refactor.declareField': 'add', 'refactor.introduceVariable': 'field-label', 'refactor.introduceField': 'field-label',
    'refactor.inlineVariable': 'collapse', 'refactor.extractMethod': 'function', 'refactor.extractConstant': 'lock-outline',
    'refactor.extractResourceString': 'quote', 'editor.extractAllStrings': 'quote', 'refactor.changeParams': 'settings',
    'refactor.constParameters': 'lock-outline', 'refactor.encapsulateField': 'shield', 'refactor.safeDelete': 'trash',
    'refactor.convertToFormat': 'format', 'refactor.completeCase': 'check', 'refactor.removeWith': 'eraser',
    'refactor.syncEdit': 'link', 'refactor.pullMembersUp': 'arrow-double-up', 'refactor.pushMembersDown': 'arrow-double-down',
    'refactor.extractSuperclass': 'arrow-up', 'refactor.extractInterface': 'plugin', 'refactor.cleanUses': 'eraser',
    'refactor.findUnit': 'file-search', 'refactor.useUnit': 'add',
    'project.viewSource': 'code', 'project.addNewProject': 'folder-new', 'project.group.add': 'add', 'project.group.open': 'folder-open',
    'project.group.activate': 'check', 'project.dependencies': 'flowchart', 'project.compileAll': 'play-all',
    'project.buildAll': 'play-all', 'project.compile': 'play', 'project.build': 'play', 'project.syntaxCheck': 'check',
    'project.clean': 'eraser', 'project.information': 'info', 'project.peInfo': 'info', 'project.runtimeDependencies': 'flowchart', 'project.formatSources': 'format',
    'project.checkSpelling': 'check', 'project.clearUnitCache': 'trash', 'project.archive': 'export',
    'project.resources': 'image', 'project.languages.add': 'add', 'project.languages.remove': 'trash',
    'project.languages.update': 'update', 'project.deployment': 'export',
    'project.manual.generate': 'book', 'project.manual.check': 'check', 'project.manual.edit': 'pen', 'project.addToRepository': 'add', 'project.saveAsTemplate': 'file-save',
    'project.options': 'settings',
    'run.runTests': 'check', 'run.testAtCursor': 'play', 'run.failedTests': 'play', 'run.repeatTests': 'refresh', 'run.stopTests': 'stop', 'run.debugTestAtCursor': 'bug', 'run.goToTest': 'link', 'run.debugTests': 'bug', 'run.profile': 'chart', 'run.attach': 'link', 'run.detach': 'close',
    'run.traceToNextLine': 'arrow-down', 'run.toCursor': 'cursor', 'run.untilReturn': 'arrow-up',
    'run.showExecutionPoint': 'crosshair', 'run.inspect': 'search', 'run.evaluate': 'function', 'run.addWatch': 'eye',
    'run.addBreakpoint.source': 'record', 'run.addBreakpoint.address': 'record', 'run.addBreakpoint.data': 'record',
    'run.addBreakpoint.module': 'record', 'run.toggleBreakpoint': 'record',
    'component.new': 'add', 'component.install': 'plugin', 'component.import': 'file-open', 'component.createTemplate': 'file-template',
    'component.installPackages': 'plugin', 'component.packageEditor': 'plugin',
    'tools.options': 'settings', 'tools.repository': 'database', 'tools.templateLibraries': 'file-template', 'tools.themeEditor': 'theme-dark', 'tools.iconExplorer': 'grid',
    'tools.importDelphiSettings': 'file-open', 'options.export': 'export', 'options.import': 'file-open',
    'tools.configureTools': 'settings', 'tools.apiClient.show': 'globe', 'tools.apiClient.new': 'file-new', 'tools.apiClient.open': 'file-open', 'tools.apiClient.importCurl': 'terminal', 'tools.apiClient.importFile': 'file-open', 'tools.apiClient.environments': 'settings', 'tools.apiClient.run': 'play', 'tools.serviceRoutes': 'list-bullet', 'tools.restartElevated': 'shield', 'tools.languageEditor': 'globe-outline', 'tools.dictionary': 'list-bullet', 'tools.terms.file': 'check', 'tools.terms.project': 'check', 'tools.terms.group': 'check',
    'view.newEditWindow': 'file-new', 'window.next': 'tab-next', 'window.list': 'list-bullet', 'window.saveFileSet': 'file-save',
    'window.openFileSet': 'folder-open', 'window.deleteFileSet': 'trash',
    'help.contents': 'help', 'help.documents': 'book', 'help.whatsNew': 'sparkles', 'help.bugReport': 'bug',
    'help.checkUpdates': 'update', 'help.about': 'about',
}

# the unit around the tables, as it is
HEADER = r"""unit IdeMenus;

{ GENERATED by tools\gen-ide-menus.py - edit the table there.

  The IDE's main menu and tool bars, as Delphi 13's. Every item is a command
  of Vcl.Commands (the IDE's open API): the menu, the tool bars and other
  programs run it by id. A command the IDE cannot do yet is there all the
  same: it says so in the output. Korean originals here, English in
  data\lang\en\ide.lang. }

interface

uses
  SysUtils, Classes, System.Lang, Vcl.Bar, Vcl.Commands;

"""

TYPES = r"""type
  TMenuEntry = record
    Level: Integer;
    { '-': a separator }
    Id: string;
    Title: PResStringRec;
    Shortcut: string;
    { a (sub)menu: its items follow, one level deeper }
    IsMenu: Boolean;
    { the screen's context the command needs ('' always): the table's when (gen-ide-menus.py CONDITIONS) }
    When: string;
    { a command with no menu item (the table's COMMANDS: the Options dialogs hold it) }
    Hidden: Boolean;
  end;

  TToolEntry = record
    Bar, Id, Icon: string;
  end;

  { a menu item's icon: the commands the tool bars do not hold }
  TMenuIcon = record
    Id, Icon: string;
  end;

const
"""

CODE = r"""
type
  { what the IDE does for a command (nil: not yet) }
  TCommandAction = reference to procedure;
  TActionFor = reference to function(const AId: string): TCommandAction;
  TNotYet = reference to procedure(const ATitle: string);

{ Every menu command into Vcl.Commands: its title (the current language), its
  shortcut, its handler (AActionFor's, or ANotYet). AOwner: the IDE's. }
procedure RegisterIdeCommands(const AActionFor: TActionFor; const ANotYet: TNotYet; AOwner: Pointer);
{ The main menu from the table: each item runs its command by id, its
  shortcut always shown (built again on a language change). }
procedure BuildIdeMenu(AMenu: TMenuBar);
{ the icon a command has on the tool bars ('' none): the menus show it in their icon column, as Delphi's }
function IconOfCommand(const AId: string): string;
{ The tool bars' buttons in one bar, a gap between the groups. }
{ AHidden: the buttons left out, comma separated - a command's id, or "bar:<name>" for a whole bar
  (standard, view, debug, ...) }
procedure BuildIdeToolBar(ABar: TToolBar; const AHidden: string = '');
{ The command a key runs ('Ctrl+S'), or False - also when it is not available now (the key goes on to the
  control: Ctrl+C in a dialog's edit box). }
function RunShortcut(const AShortcut: string): Boolean;
{ The menu's items greyed as their commands are available now (its submenus' too): as a menu opens, and on the
  shell's tick (a menu whose items are all greyed is greyed on the bar too - it must not wait for its opening). }
procedure RefreshIdeMenu(AMenu: TMenuItem);
{ A button that runs a command of the IDE. (TToolBar.AddCommandItem's name is looked up in the platform's TCommandManager,
  which does not have the IDE's commands: such a button is drawn and does nothing.) }
function AddCommandButton(ABar: TToolBar; const AId, AIcon: string): TToolItem;
{ The tool bar's buttons greyed as their commands are available now (BuildIdeToolBar's by their Tag, AddCommandButton's by
  their Name). }
procedure RefreshIdeToolBar(ABar: TToolBar);
{ A menu caption without its access key: 'Open...' for '&Open...', '열기...' for '열기(&O)...' }
function PlainCaption(const ACaption: string): string;
{ a dialog's title from its menu item's caption: the access key and the '...' left out }
function DialogCaption(const ACaption: string): string;

implementation

function PlainCaption(const ACaption: string): string;
begin
  Result := ACaption;
  var At := Pos('(&', Result);
  if (At > 0) and (At + 3 <= Length(Result)) and (Result[At + 3] = ')') then
    Delete(Result, At, 4)
  else
    Result := Result.Replace('&', '');
end;

function DialogCaption(const ACaption: string): string;
begin
  Result := PlainCaption(ACaption).TrimRight(['.']).TrimRight;
end;

{ The closures are made in functions of their own: one made in a loop body
  would share the loop's variables with every other (the last entry's). }
function TitleOf(ATitle: PResStringRec): TCommandText;
begin
  Result := function: string begin Result := PlainCaption(SRes(ATitle)); end;
end;

function HandlerOf(const AAction: TCommandAction; const ANotYet: TNotYet; ATitle: PResStringRec): TCommandHandler;
begin
  if Assigned(AAction) then
    Result := procedure(ACall: TCommandCall) begin AAction(); end
  else
    Result := procedure(ACall: TCommandCall) begin ANotYet(PlainCaption(SRes(ATitle))); end;
end;

function NotDoneYet: TFunc<Boolean>;
begin
  Result := function: Boolean begin Result := False; end;
end;

function ClickOf(const AId: string): TMenuClickEvent;
begin
  { a menu's key is run a moment later: what it could do then may be done by now (Ctrl+Z held down) }
  Result := procedure(ASender: TObject) begin RunCommandFromScreen(AId); end;
end;

function ButtonClickOf(const AId: string): TProc;
begin
  Result := procedure begin RunCommandFromScreen(AId); end;
end;

procedure RegisterIdeCommands(const AActionFor: TActionFor; const ANotYet: TNotYet; AOwner: Pointer);
begin
  for var Entry in MenuEntries do
  begin
    if (Entry.Id = '-') or Entry.IsMenu then
      Continue;
    var Action := AActionFor(Entry.Id);
    var Command := RegisterCommand(Entry.Id, TitleOf(Entry.Title), HandlerOf(Action, ANotYet, Entry.Title),
      Copy(Entry.Id, 1, Pos('.', Entry.Id) - 1), Entry.Shortcut, '', '', AOwner);
    { a command the IDE does not do yet: grey in the menus (Delphi greys what cannot run) }
    if not Assigned(Action) then
      Command.EnabledPredicate := NotDoneYet;
  end;
end;

function IconOfCommand(const AId: string): string;
begin
  Result := '';
  for var Tool in ToolEntries do
    if Tool.Id = AId then
      Exit(Tool.Icon);
  for var Menu in MenuIcons do
    if Menu.Id = AId then
      Exit(Menu.Icon);
end;

procedure BuildIdeMenu(AMenu: TMenuBar);
begin
  AMenu.Items.Clear;
  { the open menu at each level }
  var Open: array[0..7] of TMenuItem;
  for var Entry in MenuEntries do
  begin
    if Entry.Hidden then
      Continue;
    if Entry.Level = 0 then
    begin
      Open[0] := AMenu.Items.Add;
      Open[0].Caption := SRes(Entry.Title);
      Continue;
    end;
    var Parent := Open[Entry.Level - 1];
    if Entry.Id = '-' then
    begin
      Parent.AddSeparator;
      Continue;
    end;
    if Entry.IsMenu then
      Open[Entry.Level] := Parent.AddItem(SRes(Entry.Title), nil)
    else
      { the command's key now (a keymap may have changed it), else the table's }
    begin
      var Item := Parent.AddItem(SRes(Entry.Title), ClickOf(Entry.Id), if Assigned(FindCommand(Entry.Id)) then
        FindCommand(Entry.Id).Shortcut else Entry.Shortcut, IconOfCommand(Entry.Id));
      Item.Enabled := not Assigned(FindCommand(Entry.Id)) or FindCommand(Entry.Id).IsAvailable;
      { found by its command (menu.addItem's after) }
      Item.Name := Entry.Id;
    end;
  end;
end;

procedure BuildIdeToolBar(ABar: TToolBar; const AHidden: string);
begin
  ABar.Items.Clear;
  var Hidden := ',' + LowerCase(AHidden) + ',';
  var LastBar := '';
  { a group's separator ('-' in a bar) only between buttons shown: made when the next one comes }
  var GroupEnded := False;
  for var ToolIndex := 0 to High(ToolEntries) do
  begin
    var Tool := ToolEntries[ToolIndex];
    if Pos(',bar:' + LowerCase(Tool.Bar) + ',', Hidden) > 0 then
      Continue;
    if Tool.Id = '-' then
    begin
      GroupEnded := Tool.Bar = LastBar;
      Continue;
    end;
    if Pos(',' + LowerCase(Tool.Id) + ',', Hidden) > 0 then
      Continue;
    if ((LastBar <> '') and (Tool.Bar <> LastBar)) or GroupEnded then
      ABar.AddSeparator;
    GroupEnded := False;
    LastBar := Tool.Bar;
    var Command := FindCommand(Tool.Id);
    var Button := ABar.AddButton(Tool.Icon, ButtonClickOf(Tool.Id));
    { the button's entry (RefreshIdeToolBar finds its command by it) }
    Button.Tag := ToolIndex + 1;
    Button.Enabled := not Assigned(Command) or Command.IsAvailable;
    if Assigned(Command) then
      Button.Hint := Command.Caption + (if Command.Shortcut <> '' then ' (' + Command.Shortcut + ')' else '');
  end;
end;

function RunShortcut(const AShortcut: string): Boolean;
begin
  var Command := CommandForShortcut(AShortcut);
  Result := Assigned(Command) and Command.IsAvailable;
  if Result then
    ExecuteCommand(Command.Name);
end;

procedure RefreshIdeMenu(AMenu: TMenuItem);
begin
  for var Index := 0 to AMenu.Items.Count - 1 do
  begin
    var Item := AMenu.Items[Index];
    if Item.Items.Count > 0 then
      RefreshIdeMenu(Item)
    else if Item.Name <> '' then
    begin
      var Command := FindCommand(Item.Name);
      if Assigned(Command) and (Item.Enabled <> Command.IsAvailable) then
        Item.Enabled := not Item.Enabled;
    end;
  end;
end;

function AddCommandButton(ABar: TToolBar; const AId, AIcon: string): TToolItem;
begin
  Result := ABar.AddButton(AIcon, ButtonClickOf(AId));
  Result.Name := AId;
  var Command := FindCommand(AId);
  Result.Enabled := not Assigned(Command) or Command.IsAvailable;
end;

procedure RefreshIdeToolBar(ABar: TToolBar);
begin
  for var Index := 0 to ABar.Items.Count - 1 do
  begin
    var Item := ABar.Items[Index];
    var Id := if (Item.Tag >= 1) and (Item.Tag <= Length(ToolEntries)) then ToolEntries[Item.Tag - 1].Id else Item.Name;
    if Id = '' then
      Continue;
    var Command := FindCommand(Id);
    var Available := not Assigned(Command) or Command.IsAvailable;
    if Item.Enabled <> Available then
      Item.Enabled := Available;
  end;
end;

"""


def resource_name(command_id):
    return 'SCmd' + ''.join(part[:1].upper() + part[1:] for part in re.split(r'[.]', command_id))


def parse(table=MENU):
    entries = []   # (level, id, ko, en, shortcut) or (level, '-')
    for raw in table.strip('\n').splitlines():
        if not raw.strip():
            continue
        level = (len(raw) - len(raw.lstrip(' '))) // 2
        text = raw.strip()
        if text == '-':
            entries.append((level, '-', '', '', '', ''))
            continue
        parts = text.split('|')
        assert len(parts) in (4, 5), 'id | Korean | English | shortcut [| when]: ' + text
        command_id, korean, english, shortcut = parts[:4]
        when = parts[4] if len(parts) == 5 else ''
        assert shortcut == '' or re.fullmatch(r'((Shift|Ctrl|Alt)\+)*([A-Z0-9]|F\d{1,2}|Del|Ins|Enter|End|Home|Space|Tab|'
                                              r'Esc|Up|Down|Left|Right|PgUp|PgDn|Backspace)', shortcut), \
            f'{command_id}: "{shortcut}" is not a shortcut'
        assert when == '' or when in CONDITIONS, f'{command_id}: no condition "{when}" (CONDITIONS)'
        entries.append((level, command_id, korean, english, shortcut, when))
    return entries


def access_key(caption):
    """the caption's access key, upper case ('' none): 'F' for '&File' and '파일(&F)'"""
    at = caption.find('&')
    return caption[at + 1].upper() if 0 <= at < len(caption) - 1 else ''


def check(entries):
    """the table as a menu should be: each menu's access keys once (Korean and English), separators only between
    items, a submenu with items"""
    problems = []
    def menu_items(start):
        """the indexes of the items one level under entries[start]"""
        level = entries[start][0]
        found = []
        for index in range(start + 1, len(entries)):
            if entries[index][0] <= level:
                break
            if entries[index][0] == level + 1:
                found.append(index)
        return found
    for start, entry in enumerate(entries):
        if entry[1] == '-' or not (start + 1 < len(entries) and entries[start + 1][0] > entry[0]):
            continue
        items = menu_items(start)
        ids = [entries[i][1] for i in items]
        if ids and (ids[0] == '-' or ids[-1] == '-'):
            problems.append(f'{entry[1]}: a separator at its start or end')
        if any(a == b == '-' for a, b in zip(ids, ids[1:])):
            problems.append(f'{entry[1]}: two separators in a row')
        for column, language in ((2, 'Korean'), (3, 'English')):
            seen = {}
            for i in items:
                if entries[i][1] == '-':
                    continue
                key = access_key(entries[i][column])
                if key and key in seen:
                    problems.append(f'{entry[1]}: &{key} twice in {language} ({seen[key]}, {entries[i][1]})')
                seen.setdefault(key, entries[i][1])
    # the top menus' keys too
    for column, language in ((2, 'Korean'), (3, 'English')):
        tops = [access_key(e[column]) for e in entries if e[0] == 0]
        if len(tops) != len(set(tops)):
            problems.append(f'top menus: an access key twice in {language}')
    assert not problems, '\n'.join(problems)


def pascal_string(text):
    return "'" + text.replace("'", "''") + "'"


def main():
    here = Path(__file__).resolve().parent.parent
    entries = parse()
    check(entries)
    menu_count = len(entries)
    hidden = parse(COMMANDS)
    assert all(e[0] == 0 and e[1] != '-' for e in hidden), 'COMMANDS: one command a line, no indent'
    entries += [(1,) + e[1:] for e in hidden]
    # which ids have children: menus, not commands
    parents = set()
    for index, (level, command_id, *_rest) in enumerate(entries[:menu_count]):
        if command_id != '-' and index + 1 < menu_count and entries[index + 1][0] > level:
            parents.add(command_id)
    names = [resource_name(c) for _l, c, _k, _e, _s, _w in entries if c != '-']
    assert len(names) == len(set(names)), 'an id twice'
    out = [HEADER + 'resourcestring']
    for level, command_id, korean, english, shortcut, when in entries:
        if command_id != '-':
            out.append(f'  {resource_name(command_id)} = {pascal_string(korean)};')
    out.append('')
    out.append(TYPES + f'  MenuEntries: array[0..{len(entries) - 1}] of TMenuEntry = (')
    rows = []
    for index, (level, command_id, korean, english, shortcut, when) in enumerate(entries):
        hidden_entry = 'True' if index >= menu_count else 'False'
        if command_id == '-':
            rows.append(f"    (Level: {level}; Id: '-'; Title: nil; Shortcut: ''; IsMenu: False; When: ''; Hidden: False)")
        else:
            assert not (command_id in parents and when), f'{command_id}: a submenu has no condition'
            rows.append(f"    (Level: {level}; Id: {pascal_string(command_id)}; Title: @{resource_name(command_id)}; "
                        f"Shortcut: {pascal_string(shortcut)}; IsMenu: {'True' if command_id in parents else 'False'}; "
                        f"When: {pascal_string(when)}; Hidden: {hidden_entry})")
    out.append(',\n'.join(rows) + ');')
    tools = []
    for raw in TOOLBARS.strip().splitlines():
        bar, *buttons = raw.split('|')
        for button in buttons:
            command_id, icon = ('-', '') if button == '-' else button.split(':')
            tools.append((bar, command_id, icon))
    commands = {e[1] for e in entries if e[1] != '-' and e[1] not in parents}
    for _bar, command_id, _icon in tools:
        assert command_id == '-' or command_id in commands or command_id.startswith('designer.'), \
            f'tool button {command_id}: not a menu command'
    out.append('')
    out.append(f'  ToolEntries: array[0..{len(tools) - 1}] of TToolEntry = (')
    out.append(',\n'.join(f"    (Bar: {pascal_string(bar)}; Id: {pascal_string(command_id)}; Icon: {pascal_string(icon)})"
                          for bar, command_id, icon in tools) + ');')
    svg = (here.parent / 'vcl' / 'Vcl.Svg.pas').read_text(encoding='utf-8-sig')
    # the IDE's own icons too (RegisterProjectIcons)
    svg += (here / 'IdeShell.pas').read_text(encoding='utf-8-sig')
    known = set(re.findall(r"TSvgIconRegistry\.Add\('([a-z0-9-]+)'", svg))
    tooled = {c for _b, c, _i in tools}
    for command_id, icon in MENU_ICONS.items():
        assert command_id in commands, f'MENU_ICONS {command_id}: not a menu command'
        assert icon in known, f'MENU_ICONS {command_id}: no icon {icon}'
    menu_icons = [(c, i) for c, i in MENU_ICONS.items() if c not in tooled]
    out.append('')
    out.append(f'  MenuIcons: array[0..{len(menu_icons) - 1}] of TMenuIcon = (')
    out.append(',\n'.join(f"    (Id: {pascal_string(c)}; Icon: {pascal_string(i)})" for c, i in menu_icons) + ');')
    out.append(CODE + 'const')
    out.append(f'  IdeMenuItems: array[0..{len(names) - 1}] of TResStringItem = (')
    out.append(',\n'.join(f"    (Res: @{n}; Name: '{n}')" for n in names) + ');')
    out.append('')
    out.append('initialization')
    out.append("  RegisterLangStrings('IdeMenus', IdeMenuItems);")
    out.append('')
    out.append('end.')
    (here / 'IdeMenus.pas').write_text('\n'.join(out) + '\n', encoding='utf-8-sig', newline='\n')
    # English lines in data\lang\en\ide.lang (replace the generated block)
    lang = here / 'data' / 'lang' / 'en' / 'ide.lang'
    text = lang.read_text(encoding='utf-8-sig') if lang.exists() else ''
    begin, end = '# --- IdeMenus (generated) ---', '# --- end IdeMenus ---'
    tail = ''
    if begin in text:
        tail = text[text.index(end) + len(end):]
        text = text[:text.index(begin)]
    block = [begin] + [f'IdeMenus.{resource_name(command_id)}={english}' for _l, command_id, _k, english, _s, _w in entries
                       if command_id != '-'] + [end]
    text = text + '\n'.join(block) + tail
    lang.write_text(text, encoding='utf-8-sig' if False else 'utf-8', newline='\n')
    print(f'IdeMenus.pas: {len(entries)} entries, {len(tools)} tool buttons')


if __name__ == '__main__':
    main()
