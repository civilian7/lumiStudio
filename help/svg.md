# SVG 그림

이미지(`TImage`), 아이콘, 리포트의 그림에 SVG를 쓸 수 있습니다. Windows의 Direct2D가 그리므로 함께 배포할 DLL은 없습니다. Direct2D가 모르는 것은 그리기 전에 아는 꼴로 바꾸므로, Illustrator, Figma, Inkscape에서 내보낸 파일을 손보지 않고 쓸 수 있습니다.

## 그려지는 것과 안 그려지는 것

| 요소 | 그려지는 것 | 안 그려지는 것 |
|---|---|---|
| 도형, `linearGradient`, `radialGradient`, `clipPath`, 안쪽 `svg` | 모두 | `clip-path: circle(...)` 같은 CSS 도형 |
| `style`(CSS) | 태그, `.클래스`, `#아이디`, `[속성]`, `*`, 쉼표 목록, 자손(공백), 자식(`>`), `!important`, 변수 `var(--이름)` | `@media`, `@import`, `@font-face`, `+`, `~`, `:first-child` 같은 선택자 |
| 색 | 이름, `#rgb`, `#rgba`, `rgb()`, `rgba()`, `hsl()`, `currentColor` | `lab()`, `color-mix()` |
| 길이 | `px`, `pt`, `mm`, `cm`, `in`, `em`, `rem`, `%` | `calc()` |
| `use`, `symbol` | `href`와 `xlink:href` 모두 | 다른 파일을 가리키는 것 |
| `image` | 문서 안에 든 PNG, JPEG, GIF, BMP(`data:`) | 파일이나 웹의 그림, SVG 안의 SVG |
| `text`, `tspan` | 글꼴, 크기, 굵기, 기울임, 밑줄, `x`, `y`, `dx`, `dy`, `text-anchor`, `letter-spacing` | `textPath`, 세로쓰기, 글자마다 돌리는 `rotate`, 색 있는 이모지 |
| `pattern` | 도형의 채우기 | 선과 글자, 조각이 4,000개를 넘는 것 |
| `marker` | 모두 | `context-stroke` 색 |
| `mask` | 가장자리가 또렷한 것(흰 도형, `mask-type: alpha`의 불투명한 도형) | 그러데이션이나 반투명으로 흐려지는 것 |
| `filter`, `foreignObject`, `mix-blend-mode`, 애니메이션 | | 모두. 도형은 효과 없이 그려집니다. |

글자는 그리는 PC에 있는 글꼴로 그립니다. 글꼴이 없으면 목록의 다음 글꼴을 쓰고, 모두 없으면 맑은 고딕으로 그립니다. 로고처럼 모양이 똑같아야 하는 글자는 윤곽선으로 바꿔 저장하십시오.

## 빠진 것 알아내기

`SvgNotDrawn`은 그림에서 빠지는 요소의 이름을 돌려줍니다. 비어 있으면 빠진 것이 없습니다. 읽을 수 없는 문서에도 빈 목록을 돌려줍니다.

```pascal
uses
  System.Svg;

var Missing := SvgNotDrawn(TFile.ReadAllText(FileName));
if Missing <> nil then
  ShowMessage('그리지 못하는 요소: ' + string.Join(', ', Missing));   // filter, textPath
```

## 바깥에서 온 파일

SVG 안에 적힌 주소는 열지 않습니다. 웹이나 파일의 그림과 글꼴, 외부 개체(XXE)를 읽지 않으므로 남이 준 파일을 그려도 접속이 생기지 않습니다. 서로를 거듭 가리켜 끝없이 늘어나는 `use`와 `ENTITY`는 정해진 양에서 멈춥니다. 이때 `SvgNotDrawn`에 `use`가 나옵니다.

## 크기

`width`와 `height`를 그림의 크기로 씁니다. 단위가 있으면 1인치를 96픽셀로 셈합니다(`210mm`는 794픽셀). 둘 다 없으면 `viewBox`의 크기입니다.
