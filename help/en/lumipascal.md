# lumiPascal Reference

Run lumiPascal examples and compare them with traditional Pascal.

This manual calls the extended Pascal dialect **lumiPascal**. The compiler is **MoonCompiler**. Its lumi profile uses unleashed mode, UTF-8 sources and Double real literals. The compiler options retain their original names. Some syntax requires this profile.

## Prepare a console project

1. Choose **File > New > Console Application** and create a disposable project.
2. Open **Project > View Source**. Replace the program from program to end. with one complete example. Omit per-file mode directives.
3. Save all with Ctrl+Shift+S and run with Ctrl+Shift+F9. If the window closes, run `lumi run .` from the project directory.
4. Compare the output and change one input. See [build and run](build-run.md) for diagnostics.

**Learning path**

[Program structure and first run](pascal-basics.md) → [Conditions, match and loop steps](pascal-choices.md) → [Missing values and safe navigation](pascal-missing.md) → [lumiPascal workshop • Orders and delivery](language-guide.md)

Start with the [syntax comparison](syntax-comparison.md). Look up classes in the [RTL/VCL Reference](rtl-vcl.md) and tools in the [IDE guide](ide.md).

## Start here

- [Program structure and first run](pascal-basics.md)
- [Traditional and extended Pascal compared](syntax-comparison.md)
- [Code tokens and execution time](pascal-measurements.md)
- [lumiPascal syntax quick reference](language.md)
- [lumiPascal workshop • Orders and delivery](language-guide.md)

## Language structure and types

- [Units, uses, interface and implementation](pascal-units.md)
- [Variables, inference and lifetime](pascal-variables.md)
- [Numeric types, conversions and division](pascal-numbers.md)
- [Operator precedence and Boolean expressions](pascal-operators.md)
- [String literals, interpolation and multiline text](pascal-strings.md)
- [Enumerations and set operations](pascal-sets.md)

## Decisions and loops

- [Conditions, match and loop steps](pascal-choices.md)
- [Loops, Break and Continue](pascal-loops.md)
- [Missing values and safe navigation](pascal-missing.md)
- [Type patterns, member patterns and when guards](pascal-patterns.md)

## Arrays and collections

- [Static arrays, dynamic arrays and copying](pascal-arrays.md)
- [Lists, dictionaries and slices](pascal-sequences.md)

## Functions and parameters

- [Value, const, var and out parameters](pascal-params.md)
- [Overloads, defaults and named arguments](pascal-overloads.md)
- [Tuples, named arguments and lambdas](pascal-routines.md)

## Object-oriented programming and generics

- [Records, object initializers and properties](pascal-records.md)
- [Class inheritance and virtual methods](pascal-classes.md)
- [Implementing interfaces and reference counting](pascal-interfaces.md)
- [Generic types and functions](pascal-generics.md)

## Resource management and exceptions

- [Resource cleanup with autofree and defer](pascal-cleanup.md)
- [Raising, handling and reraising exceptions](pascal-exceptions.md)
- [Exception filters and caller details](pascal-failures.md)

## Iterators and concurrency

- [Read rows on demand with yield](pascal-lazyrows.md)
- [Start a task and await its result](pascal-tasks.md)
- [Parallel loops and shared state](pascal-workers.md)
