# Known issues

## The customers sample's self-test (`..\samples\customers`, beside this repository, `lumi test`)

`python -I tests/run_tests.py` does not run it (set `LUMI_TEST_CUSTOMERS=1` to include it). 49 of its 59 checks pass; these
fail since the controls of the platform and of SC were merged into one set (`Vcl.*`):

- `TButton` (`Vcl.Buttons`) draws with its own style system (`ResolvedStyle`), so the form sheet's `#SaveButton` rule
  (accent background) and the application sheet's accent are computed but not drawn; the checks that read the pixels fail
  (css: the save button is drawn in the accent color; a new application sheet at run time; theme: light background and
  accent; theme: @media (prefers-color-scheme: dark)).
- A double-click on a `TGrid` cell does not start editing (double-click starts editing; edited value; one row marked
  modified; server stored the edited phone).
- The UIA `set` of the search edit finds no value pattern, and one check raises `EJsonCastException` after the failed edit.
