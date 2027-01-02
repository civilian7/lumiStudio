# Applications in several languages

Declare the application's texts as `resourcestring` and keep one `.lang` file per language. Tools > Language Editor translates the IDE's own texts, not your application's. The files in the toolchain's `msg` folder are the compiler's error and warning messages; applications do not use them.

## Steps

1. Declare the texts shown on screen as `resourcestring` in a unit's **interface** section, with the word `resourcestring` on a line of its own.
2. Choose **Project > Languages > Add** and enter a language code (`en`, `ko`, `ja` and so on). This makes `data\lang\<code>\<project>.lang` and `ProjectLanguages.pas`, which registers the texts.
3. Translate what follows `=` in the `.lang` file. An empty value shows the text in the source. Write a line break as `\n`.
4. Read a text in code with `SRes(@SName)`. The bare name gives the text in the source.
5. After adding or changing texts, run **Project > Languages > Update Language Files**. Lines you have translated stay as they are.

## Example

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

`ResolveLanguage('auto')` returns `ko` when the Windows display language is Korean and `en` otherwise. For another language pass its code, as in `ChangeLanguage('ja')`; `AvailableLanguages` lists the languages that have files.

## Following lumiStudio's language

A tool that goes with lumiStudio (a designer, a viewer) shows in the language chosen in the IDE. Call this once before the forms are made.

```pascal
FollowStudioLanguage(GetEnvironmentVariable('MYTOOL_LANG'));
```

- The language is the first there is of: the value passed, the environment variable `LUMI_LANG`, the language chosen in lumiStudio, the Windows display language.
- A language the tool has no texts of shows as English.
- A change in lumiStudio is taken at the tool's next start.
- `StudioLanguage` returns the code of the language chosen in lumiStudio, or an empty string when none was chosen.

## Watch out for

- Texts written in a form file (`.form`), such as `Caption`, are not translated by themselves. Set them in code, as `ApplyTexts` does.
- A `resourcestring` in the **implementation** section does not go into the language files. Refactor > Extract Resource String declares it in the interface.
- Many control-library texts are Korean in the source. When the project has a `data\lang\en` folder, `lumi build` also puts the platform's `en.lang` beside the program. A key written in the project's `data\lang\en\*.lang` wins.
- The program reads `data\lang` beside the executable. Ship that folder with it.
