{ The IDE's core packages: its code editor (vcleditor, vcleditorcode) and the packages under it. The IDE runs on
  them, so they are protected:
  - Component > Install Packages refuses a package that has one of their units compiled in (IdeShell,
    CorePackageConflicts): two copies of a unit in one process.
  - a commit that changes their sources needs the IDE's self-test run after the change, with nothing failing
    (tools\githooks\check_core_tests.py reads this list). }
IdeCorePackages: array[0..7] of string = ('rtlwin', 'rtl', 'rtlwinx', 'vcl', 'vclctrls', 'vcleditor', 'vcleditorcode', 'designide');
