"""The controls' utility classes (Tailwind's names, the properties SC's controls draw).

    python -I source/vcl/tools/gen-utility-css.py

writes source/vcl/Vcl.StyleUtility.inc: the sheet as a Pascal constant, Vcl.Style's utility layer (over the
preset, under the application's sheet - an application rule still wins). Every application has the classes:
StyleClass := 'bg-blue-600 text-white rounded-lg font-semibold' on a control.

Only what Vcl.Style draws: background, color, border color and width, corner radius, font family, size, weight and
style. Not padding (Vcl.Style reads it but does not draw it yet), not layout (flex, gap: FlowPanel and GridPanel have
properties), not state variants (hover:bg-x - a class name has no colon here).
"""
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONTROLS = HERE.parent / 'controls'

SHADES = ['50', '100', '200', '300', '400', '500', '600', '700', '800', '900', '950']
# Tailwind CSS v3 default palette
PALETTE = {
    'slate': 'f8fafc f1f5f9 e2e8f0 cbd5e1 94a3b8 64748b 475569 334155 1e293b 0f172a 020617',
    'gray': 'f9fafb f3f4f6 e5e7eb d1d5db 9ca3af 6b7280 4b5563 374151 1f2937 111827 030712',
    'zinc': 'fafafa f4f4f5 e4e4e7 d4d4d8 a1a1aa 71717a 52525b 3f3f46 27272a 18181b 09090b',
    'neutral': 'fafafa f5f5f5 e5e5e5 d4d4d4 a3a3a3 737373 525252 404040 262626 171717 0a0a0a',
    'stone': 'fafaf9 f5f5f4 e7e5e4 d6d3d1 a8a29e 78716c 57534e 44403c 292524 1c1917 0c0a09',
    'red': 'fef2f2 fee2e2 fecaca fca5a5 f87171 ef4444 dc2626 b91c1c 991b1b 7f1d1d 450a0a',
    'orange': 'fff7ed ffedd5 fed7aa fdba74 fb923c f97316 ea580c c2410c 9a3412 7c2d12 431407',
    'amber': 'fffbeb fef3c7 fde68a fcd34d fbbf24 f59e0b d97706 b45309 92400e 78350f 451a03',
    'yellow': 'fefce8 fef9c3 fef08a fde047 facc15 eab308 ca8a04 a16207 854d0e 713f12 422006',
    'lime': 'f7fee7 ecfccb d9f99d bef264 a3e635 84cc16 65a30d 4d7c0f 3f6212 365314 1a2e05',
    'green': 'f0fdf4 dcfce7 bbf7d0 86efac 4ade80 22c55e 16a34a 15803d 166534 14532d 052e16',
    'emerald': 'ecfdf5 d1fae5 a7f3d0 6ee7b7 34d399 10b981 059669 047857 065f46 064e3b 022c22',
    'teal': 'f0fdfa ccfbf1 99f6e4 5eead4 2dd4bf 14b8a6 0d9488 0f766e 115e59 134e4a 042f2e',
    'cyan': 'ecfeff cffafe a5f3fc 67e8f9 22d3ee 06b6d4 0891b2 0e7490 155e75 164e63 083344',
    'sky': 'f0f9ff e0f2fe bae6fd 7dd3fc 38bdf8 0ea5e9 0284c7 0369a1 075985 0c4a6e 082f49',
    'blue': 'eff6ff dbeafe bfdbfe 93c5fd 60a5fa 3b82f6 2563eb 1d4ed8 1e40af 1e3a8a 172554',
    'indigo': 'eef2ff e0e7ff c7d2fe a5b4fc 818cf8 6366f1 4f46e5 4338ca 3730a3 312e81 1e1b4b',
    'violet': 'f5f3ff ede9fe ddd6fe c4b5fd a78bfa 8b5cf6 7c3aed 6d28d9 5b21b6 4c1d95 2e1065',
    'purple': 'faf5ff f3e8ff e9d5ff d8b4fe c084fc a855f7 9333ea 7e22ce 6b21a8 581c87 3b0764',
    'fuchsia': 'fdf4ff fae8ff f5d0fe f0abfc e879f9 d946ef c026d3 a21caf 86198f 701a75 4a044e',
    'pink': 'fdf2f8 fce7f3 fbcfe8 f9a8d4 f472b6 ec4899 db2777 be185d 9d174d 831843 500724',
    'rose': 'fff1f2 ffe4e6 fecdd3 fda4af fb7185 f43f5e e11d48 be123c 9f1239 881337 4c0519',
}
SINGLE = {'white': '#ffffff', 'black': '#000000', 'transparent': 'transparent'}
COLOR_PROPS = [('bg', 'background-color'), ('text', 'color'), ('border', 'border-color')]
RADIUS = [('rounded-none', 0), ('rounded-sm', 2), ('rounded', 4), ('rounded-md', 6), ('rounded-lg', 8),
          ('rounded-xl', 12), ('rounded-2xl', 16), ('rounded-3xl', 24), ('rounded-full', 9999)]
BORDER = [('border-0', 0), ('border', 1), ('border-2', 2), ('border-4', 4), ('border-8', 8)]
# Tailwind's sizes in px (rem x 16)
TEXT = [('xs', 12), ('sm', 14), ('base', 16), ('lg', 18), ('xl', 20), ('2xl', 24), ('3xl', 30), ('4xl', 36),
        ('5xl', 48), ('6xl', 60), ('7xl', 72), ('8xl', 96), ('9xl', 128)]
FONT = [('font-sans', 'font-family: "Segoe UI"'), ('font-mono', 'font-family: "Cascadia Mono"'),
        ('font-serif', 'font-family: "Georgia"'),
        # Vcl.Style draws regular and bold only: semibold and up are bold
        ('font-semibold', 'font-weight: bold'), ('font-bold', 'font-weight: bold'),
        ('font-extrabold', 'font-weight: bold'), ('font-black', 'font-weight: bold'), ('italic', 'font-style: italic')]


def rules():
    out = []
    for prefix, prop in COLOR_PROPS:
        for name, value in SINGLE.items():
            out.append('.%s-%s { %s: %s; }' % (prefix, name, prop, value))
        for color, values in PALETTE.items():
            for shade, hex_ in zip(SHADES, values.split()):
                out.append('.%s-%s-%s { %s: #%s; }' % (prefix, color, shade, prop, hex_))
    out += ['.%s { border-radius: %dpx; }' % (name, px) for name, px in RADIUS]
    out += ['.%s { border-width: %dpx; }' % (name, px) for name, px in BORDER]
    out += ['.text-%s { font-size: %dpx; }' % (name, px) for name, px in TEXT]
    out += ['.%s { %s; }' % (name, decl) for name, decl in FONT]
    return out


def main():
    lines = rules()
    inc = ["{ The controls' utility classes: Tailwind CSS's names and palette for what the controls draw.",
           '  Generated by source/vcl/tools/gen-utility-css.py - edit that, not this. }',
           'const',
           '  UtilitySheet =']
    for index, line in enumerate(lines):
        end = ';' if index == len(lines) - 1 else ' +'
        inc.append("    '%s' + sLineBreak%s" % (line.replace("'", "''"), end))
    (CONTROLS / 'Vcl.StyleUtility.inc').write_text('\n'.join(inc) + '\n', encoding='utf-8', newline='\n')
    print('utility classes: %d rules' % len(lines))


if __name__ == '__main__':
    main()
