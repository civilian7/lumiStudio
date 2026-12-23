# GitHub Actions로 자동 빌드하기

GitHub에 올린 프로젝트를 푸시할 때마다 GitHub의 PC(러너)에서 빌드하고 테스트하게 합니다. 버전 태그를 올리면 설치 파일까지 만들어 릴리스 초안에 붙입니다.

`lumi ci init`이 여기에 필요한 워크플로 파일을 만들어 줍니다. lumiStudio 0.4.0부터 쓸 수 있습니다.

## 시작하기

프로젝트가 Git 저장소에 있고 GitHub에 올라가 있어야 합니다. 저장소 폴더에서 다음을 실행합니다.

```console
lumi ci init
git add .github/workflows/lumi.yml
git commit -m "Build with GitHub Actions"
git push
```

첫 줄은 저장소 맨 위에 `.github/workflows/lumi.yml`을 만들고 찾은 프로젝트를 보여 줍니다.

```text
  build Shop
  tests ShopTests
  wrote C:\Work\Shop\.github\workflows\lumi.yml
ci: ok
```

푸시한 뒤 GitHub 저장소의 **Actions** 탭을 열면 진행 상황이 보입니다. 처음에는 lumi를 내려받아 설치하느라 더 걸리고 다음부터는 저장해 둔 것을 씁니다.

`out` 폴더는 커밋하지 마세요. IDE에서 새로 만든 프로젝트는 `.gitignore`에 이미 들어 있습니다.

## 언제 무엇을 하나

| 언제 | 하는 일 |
|---|---|
| 브랜치에 푸시 | 빌드, 테스트 |
| 풀 리퀘스트 | 빌드, 테스트 |
| `v`로 시작하는 태그 푸시 | 빌드, 테스트, 설치 파일, 릴리스 초안 |
| Actions 탭에서 **Run workflow** | 고른 브랜치를 빌드, 테스트 |

**Run workflow**는 워크플로 파일이 기본 브랜치에 있어야 나타납니다.

빌드 오류나 실패한 테스트가 있으면 실행이 실패로 끝나고 풀 리퀘스트의 **Files changed**에서 해당 줄에 메시지가 붙습니다.

## 어떤 프로젝트가 들어가나

지정한 폴더와 그 아래에서 `.lumiproj`를 모두 찾습니다. `out`과 `node_modules`, 이름이 점으로 시작하는 폴더는 보지 않습니다.

| 프로젝트 | 빌드 | 테스트 | 설치 파일 |
|---|---|---|---|
| 프로그램(`.fpr`) | 예 | | 예 |
| 패키지(`.fpk`) | 예 | | |
| `LumiTests`를 쓰는 테스트 프로젝트 | 예 | 예 | |
| `sign` 설정이 있는 프로그램 | 예 | | 아니요(LUMI0092) |
| 서버 프로젝트 | 아니요(LUMI0091) | | |

저장소에 프로젝트가 여럿인데 일부만 넣으려면 폴더를 지정합니다. 파일은 그래도 저장소 맨 위에 생깁니다.

```console
lumi ci init apps\Shop
```

## 테스트 결과 보기

테스트 프로젝트가 있으면 실행 화면 아래의 **Artifacts**에 `test-results`가 생깁니다. 프로젝트마다 JUnit 형식의 XML 파일이 하나씩 들어 있습니다.

테스트가 120초 동안 아무 반응이 없으면 멈추고 실패로 처리합니다. 더 오래 걸리는 테스트가 있으면 테스트 프로젝트의 `.lumiproj`에 초 단위로 적습니다.

```json
"testTimeout": 300
```

러너에는 여러분의 데이터베이스나 사내 서버가 없습니다. 그런 곳에 접속하는 테스트는 별도 프로젝트로 나누고 워크플로에서 빼는 편이 좋습니다.

## 릴리스 만들기

1. `.lumiproj`에서 `versionInfo`의 `version`을 새 버전으로 고치고 커밋합니다.
2. 같은 버전으로 태그를 만들어 푸시합니다.

   ```console
   git tag v1.2.0
   git push origin v1.2.0
   ```

3. 실행이 끝나면 저장소의 **Releases**에 초안이 생깁니다. 설치 파일과 설명을 확인하고 **Publish release**를 누릅니다.

설치 파일의 버전은 태그가 아니라 `versionInfo`에서 옵니다. 1번을 빠뜨리면 `v1.2.0` 릴리스에 이전 버전의 설치 파일이 붙습니다.

초안은 저장소에 쓰기 권한이 있는 사람에게만 보입니다.

## 코드 서명을 쓴다면

인증서가 러너에 없어서 `sign` 설정이 있는 프로그램은 빌드만 합니다. 설치 파일은 인증서가 있는 PC에서 `lumi package`로 만들어 릴리스에 직접 올립니다.

## 워크플로 고치기

`lumi.yml`은 만든 뒤로 자유롭게 고쳐도 됩니다. `lumi`는 이 파일을 다시 쓰지 않습니다.

### 프로젝트 더하기

빌드 단계 뒤에 같은 모양으로 적습니다. 폴더는 저장소 맨 위에서부터 씁니다.

```yaml
      - name: 'Build Admin'
        run: |
          lumi build 'apps/Admin' --format=github
```

직접 고친 내용이 없다면 파일을 다시 만드는 편이 간단합니다. `--force`는 지금 파일을 덮어씁니다.

```console
lumi ci init --force
```

### 코드 검사 더하기

```yaml
      - name: Check the code
        run: |
          lumi lint 'Shop' --format=github
          if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
          lumi format 'Shop' --check --format=github
```

`lumi format --check`는 정리하지 않은 파일이 있으면 실패합니다.

### main 브랜치만 빌드하기

```yaml
on:
  push:
    branches: ['main']
    tags: ['v*']
```

`push` 부분만 바꾸고 `pull_request`와 `workflow_dispatch`는 그대로 둡니다.

### lumi 버전 올리기

러너는 `LUMI_VERSION`에 적힌 버전을 설치합니다. PC의 lumiStudio를 업데이트하면 이 값도 함께 바꿉니다.

```yaml
env:
  LUMI_VERSION: '0.4.0'
```

## 문제가 생기면

**`no lumi release ...`로 설치가 실패합니다**
`LUMI_VERSION`에 해당하는 릴리스가 없습니다. [릴리스 목록](https://github.com/civilian7/lumiStudio/releases)에 있는 버전으로 고칩니다.

**PC에서는 되는데 러너에서 유닛이나 파일을 찾지 못합니다**
커밋하지 않은 파일이 있거나, `paths`가 저장소 밖의 폴더를 가리키는 경우입니다. 다른 폴더에 저장소를 새로 받아 `lumi build`를 해 보면 PC에서도 같은 오류를 볼 수 있습니다. `lumi lib add`로 더한 패키지도 러너에는 없습니다.

**`lumi.yml is there already`(LUMI0090)**
워크플로가 이미 있습니다. 덮어써도 되면 `--force`를 붙입니다.

**`no project to build here`(LUMI0090)**
지정한 폴더 아래에 `.lumiproj`가 없거나 서버 프로젝트만 있습니다.

**푸시가 `workflow` 권한 때문에 거절됩니다**
GitHub 로그인에 쓰는 토큰에 워크플로를 고칠 권한이 없습니다. GitHub CLI를 쓴다면 `gh auth refresh -s workflow`로 권한을 더합니다.

**릴리스 초안을 만들지 못합니다**
같은 태그의 릴리스가 이미 있는지 봅니다. 있으면 지우고 실패한 작업만 다시 실행합니다.

**30분에서 멈춥니다**
작업의 제한 시간입니다. 빌드가 원래 오래 걸리면 `timeout-minutes`를 늘립니다.

## 비용

GitHub는 비공개 저장소의 실행 시간을 요금제의 사용량에서 뺍니다. 윈도우 러너는 리눅스보다 빨리 줄어듭니다. 지금 요금은 GitHub의 [Actions 요금 안내](https://docs.github.com/en/billing/concepts/product-billing/github-actions)에서 확인하세요.
