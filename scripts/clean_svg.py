import re, sys
def clean(svg):
    # secondary (duotone) layers carry their opacity in a CSS var; make it a plain attribute
    svg = re.sub(r'style="color: var\(--solar-secondary-color, currentColor\); opacity: var\(--solar-secondary-opacity, 0\.5\)"', 'opacity="0.5"', svg)
    svg = svg.replace('currentColor', '#000000')
    svg = re.sub(r'\sclass="[^"]*"', '', svg)
    return svg
src, dst = sys.argv[1], sys.argv[2]
open(dst, 'w').write(clean(open(src).read()))
