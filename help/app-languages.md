# 앱을 여러 언어로 만들기

앱의 문구를 `resourcestring`으로 두고 언어마다 `.lang` 파일을 만듭니다. 도구 > 언어 편집기는 IDE의 문구를 번역하는 곳이며 앱과는 상관없습니다. 툴체인의 `msg` 폴더에 있는 파일은 컴파일러의 오류·경고 메시지이며 앱이 쓰지 않습니다.

## 순서

1. 화면에 나오는 문구를 유닛의 **interface** 부분에 `resourcestring`으로 선언합니다. `resourcestring`은 한 줄에 따로 씁니다.
2. **프로젝트 > 언어 > 추가**에서 언어 코드(`en`, `ko`, `ja` 등)를 입력합니다. `data\lang\<코드>\<프로젝트>.lang` 파일과 문구를 등록하는 `ProjectLanguages.pas`가 생깁니다.
3. `.lang` 파일에서 `=` 뒤를 번역합니다. 값을 비우면 소스의 문구가 나옵니다. 줄 바꿈은 `\n`으로 씁니다.
4. 코드에서 문구를 `SRes(@SName)`으로 읽습니다. 이름만 쓰면 소스의 문구가 나옵니다.
5. 문구를 더하거나 고친 뒤에는 **프로젝트 > 언어 > 언어 파일 갱신**을 실행합니다. 이미 번역한 줄은 그대로 둡니다.

## 예

```pascal
interface

uses
  System.Lang, Vcl.Forms, Vcl.Labels;

resourcestring
  SCaption = 'Language demo';
  SGreeting = 'Hello, %s';

type
  TMainForm = class(TForm)
    Greeting: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FObserver: Integer;
    procedure ApplyTexts;
  end;

implementation

{$R *.form}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FObserver := RegisterLanguageObserver(ApplyTexts);
  ChangeLanguage(ResolveLanguage('auto'));
  ApplyTexts;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  UnregisterLanguageObserver(FObserver);
end;

procedure TMainForm.ApplyTexts;
begin
  Caption := SRes(@SCaption);
  Greeting.Caption := SRes(@SGreeting, ['Kim']);
end;
```

`data\lang\ko\LangDemo.lang`:

```
@lang=한국어
MainUnit.SCaption=언어 데모
MainUnit.SGreeting=안녕하세요, %s
```

`ResolveLanguage('auto')`는 Windows 표시 언어가 한국어면 `ko`, 아니면 `en`을 돌려줍니다. 다른 언어는 `ChangeLanguage('ja')`처럼 코드를 직접 넘깁니다. `AvailableLanguages`는 언어 파일이 있는 언어를 알려 줍니다.

## lumiStudio의 언어를 따르기

lumiStudio와 함께 쓰는 도구(디자이너, 뷰어 같은 것)는 IDE에서 고른 언어로 보이게 합니다. 폼을 만들기 전에 한 번 부릅니다.

```pascal
FollowStudioLanguage(GetEnvironmentVariable('MYTOOL_LANG'));
```

- 언어는 넘긴 값, 환경 변수 `LUMI_LANG`, lumiStudio에서 고른 언어, Windows 표시 언어 순으로 먼저 있는 것입니다.
- 도구에 그 언어의 문구가 없으면 영어로 보입니다.
- lumiStudio에서 언어를 바꾸면 도구를 다시 시작할 때 따라갑니다.
- `StudioLanguage`는 lumiStudio에서 고른 언어 코드만 돌려줍니다. 고른 적이 없으면 빈 글입니다.

## 주의할 점

- 폼 파일(`.form`)에 적은 `Caption` 같은 문구는 저절로 번역되지 않습니다. 위의 `ApplyTexts`처럼 코드에서 넣습니다.
- **implementation** 부분의 `resourcestring`은 언어 파일에 들어가지 않습니다. 리팩터링 > 리소스 문자열 추출은 선언을 interface에 만듭니다.
- 컨트롤 라이브러리의 문구 가운데 상당수는 소스가 한국어입니다. 프로젝트에 `data\lang\en` 폴더가 있으면 `lumi build`가 플랫폼의 `en.lang`을 실행 파일 옆에 함께 넣습니다. 프로젝트의 `data\lang\en\*.lang`에 같은 키를 적으면 그 값이 먼저입니다.
- 프로그램은 실행 파일 옆의 `data\lang`을 읽습니다. 배포할 때 이 폴더를 함께 넣습니다.
