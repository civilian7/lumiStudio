# lumiStudio 시작 페이지 바꾸기

시작 페이지는 JSON 파일 하나로 정합니다.

## 어느 파일을 쓰나

- `%LOCALAPPDATA%\Lumi\lumiStudio\welcome.json` 이 있으면 이 파일을 씁니다.
- 없으면 IDE 옆의 `data\welcome.json`(기본값)을 씁니다.

명령 `welcome.customize` 를 실행하면 사용자 파일을 편집기로 엽니다. 처음이면 기본값을 복사해 둡니다. 저장하면 시작 페이지가 바로 바뀝니다.

바깥 프로그램이나 플러그인이 파일을 고쳤다면 `welcome.reload` 를 실행합니다(예: `lumi ide call welcome.reload`).

## 형식

```json
{
  "title": "lumiStudio",
  "sections": [
    { "heading": "@SWelcomeNew", "items": [ { "command": "file.new.vclApp" } ] },
    { "heading": "@SWelcomeRecent", "recent": 10 },
    { "heading": "우리 팀", "items": [
        { "caption": "개발 문서", "url": "https://example.com/docs" },
        { "caption": "공용 라이브러리", "folder": "D:\\work\\lib" },
        { "caption": "작업 메모", "file": "D:\\work\\notes.md" },
        { "caption": "전체 빌드", "command": "project.buildAll" }
    ] }
  ]
}
```

- `title`: 맨 위 이름입니다.
- `heading`: 구역 제목입니다.
  - `@이름` 으로 쓰면 IDE 의 화면 문자열을 현재 언어로 보여 줍니다(`@SWelcomeNew`, `@SWelcomeOpen`, `@SWelcomeRecent` 등).
  - 그 밖에는 쓴 글자를 그대로 보여 줍니다.
- `recent`: 그 구역에 최근 프로젝트를 이 개수만큼 보여 줍니다. 최근 프로젝트가 없으면 구역째 숨깁니다.
- `items`: 링크 목록입니다. 항목마다 아래 중 하나를 씁니다.
  - `command`: IDE 명령 id. 명령 목록은 `lumi ide commands` 로 볼 수 있습니다. `caption` 을 비우면 명령의 제목을 씁니다.
  - `folder`: 프로젝트로 열 폴더
  - `file`: 편집기로 열 파일
  - `url`: 브라우저로 열 주소
