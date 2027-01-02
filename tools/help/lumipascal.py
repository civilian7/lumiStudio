"""Highlight lumiPascal in code blocks and syntax comparison tables."""
import re

from pygments.lexer import RegexLexer, include, words, bygroups
from pygments.lexers.pascal import DelphiLexer
from pygments.token import Comment, Keyword, Name, Number, Operator, Punctuation, String, Text
from pymdownx.highlight import Highlight, HighlightExtension


class LumiPascalLexer(RegexLexer):
    name = "lumiPascal"
    aliases = ["lumipascal", "pascal"]
    flags = re.IGNORECASE | re.MULTILINE
    base = DelphiLexer()
    keywords = base.keywords | base.DIRECTIVES | base.FUNCTION_MODIFIERS | set("""
        async await parallel lock trylock defer autofree match when step yield
        threadstatic static sealed helper reference read write default virtual
        override overload abstract inline reintroduce strict operator generic
    """.split())
    builtins = base.builtins | set("""
        nameof swapvalues callermembername callerlinenumber callerfilename
        sizeof length high low setlength exit break continue assigned
    """.split())
    types = base.BUILTIN_TYPES | set("""
        nativeint nativeuint uint64 int64 unicodestring ansistring tarray
    """.split())
    tokens = {
        "root": [
            (r"\s+", Text.Whitespace),
            (r"//[^\n]*", Comment.Single),
            (r"(?s:\{\$.*?\}|\(\*\$.*?\*\))", Comment.Preproc),
            (r"(=>)(\s*)(\{)", bygroups(Operator, Text.Whitespace, Punctuation), "lambda"),
            (r"(?s:\{.*?\}|\(\*.*?\*\))", Comment.Multiline),
            (r"(?s:'''[ \t]*\n.*?\n[ \t]*''')", String),
            (r"\$'", String, "interpolated"),
            (r"'(?:''|[^'\n])*'", String),
            (r"#(?:\$[\da-f]+|\d+)", String.Char),
            (r"\$[\da-f_]+", Number.Hex),
            (r"%[01_]+", Number.Bin),
            (r"\d[\d_]*(?:\.[\d_]+)?(?:e[+-]?\d+)?", Number),
            (r"\?\?=|\?\?|\?\.|=>|:=|\.\.|<>|[+*/<>-]=|[?=+*/<>^@-]", Operator),
            (r"[,;:()\[\].]", Punctuation),
            (r"&\w+|(?<=\.)[^\W\d]\w*", Name),
            (r"(function|procedure|constructor|destructor)(\s+)([\w.]+)",
             bygroups(Keyword, Text.Whitespace, Name.Function)),
            (words(("true", "false", "nil"), suffix=r"\b"), Keyword.Constant),
            (words(types, suffix=r"\b"), Keyword.Type),
            (words(keywords, suffix=r"\b"), Keyword),
            (words(builtins, suffix=r"\b"), Name.Builtin),
            (r"[^\W\d]\w*", Name),
            (r".", Text),
        ],
        "interpolated": [
            (r"''|\{\{|\}\}", String.Escape),
            (r"'", String, "#pop"),
            (r"\{", String.Interpol, "expression"),
            (r"[^'{}]+|\}", String),
        ],
        "lambda": [
            (r"\}", Punctuation, "#pop"),
            include("root"),
        ],
        "expression": [
            (r"\}", String.Interpol, "#pop"),
            include("root"),
        ],
    }


class ManualHighlight(Highlight):
    def get_lexer(self, src, language, inline, stripnl):
        if language and language.lower() in LumiPascalLexer.aliases:
            return LumiPascalLexer(stripnl=stripnl), "lumipascal"
        return super().get_lexer(src, language, inline, stripnl)


class ManualExtension(HighlightExtension):
    def get_pymdownx_highlighter(self):
        return ManualHighlight


def on_config(config):
    extensions = config.markdown_extensions
    extensions[extensions.index("pymdownx.highlight")] = ManualExtension()
