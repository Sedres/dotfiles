import os, shutil, re

SRC = "/usr/share/icons/Papirus-Dark"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Uniform")

# Read colors from matugen gtk.css
accent = "#fbb0d7"
fgdim = "#9c8d93"
try:
    css = open(os.path.expanduser("~/.config/gtk-3.0/gtk.css")).read()
    m = re.search(r'@define-color\s+accent\s+([#0-9a-fA-F]+)', css)
    if m: accent = m.group(1)
    m = re.search(r'@define-color\s+fg-dim\s+([#0-9a-fA-F]+)', css)
    if m: fgdim = m.group(1)
except Exception:
    pass
print(f"accent={accent}  fg-dim={fgdim}")

# Sidebar (neutral) vs interior (accent)
SIDEBAR = {"places", "devices", "panel"}
INTERIOR = {"actions", "mimetypes", "apps", "categories", "status", "emblems", "emotes", "animations"}
TARGET = SIDEBAR | INTERIOR
SIZES = ["16x16","18x18","22x22","24x24","32x32","42x42","48x48","64x64","96x96","128x128"]

if os.path.exists(DST): shutil.rmtree(DST)
os.makedirs(DST)

dirs_lines = [f"{sz}/{ctx}" for sz in SIZES for ctx in sorted(TARGET)]
sections = []
for sz in SIZES:
    for ctx in sorted(TARGET):
        sections.append(f"[{sz}/{ctx}]\nSize={sz.split('x')[0]}\nContext={ctx.capitalize()}\nType=Scalable\n")
idx = f"""[Icon Theme]
Name=Papirus-Uniform
Comment=Papirus: barra lateral en {fgdim}, interior en acento {accent} (matugen)
Inherits=Papirus-Dark
Directories={",".join(dirs_lines)}

""" + "\n".join(sections)
open(os.path.join(DST,"index.theme"),"w").write(idx)

count_sb = count_in = 0
for root,_,files in os.walk(SRC):
    rel = os.path.relpath(root, SRC)
    parts = rel.split(os.sep)
    if len(parts)<2 or parts[1] not in TARGET or parts[0] not in SIZES:
        continue
    color = fgdim if parts[1] in SIDEBAR else accent
    dstdir = os.path.join(DST, rel)
    os.makedirs(dstdir, exist_ok=True)
    for fn in files:
        if not fn.endswith(".svg"): continue
        svg = open(os.path.join(root,fn)).read()
        svg = re.sub(r'ColorScheme-(Highlight|NeutralText|PositiveText|NegativeText)', 'ColorScheme-Text', svg)
        svg = re.sub(r'(<style[^>]*>)(.*?)(</style>)',
                     r'\1\n   .ColorScheme-Text { color:'+color+r'; }\n  \3',
                     svg, count=1, flags=re.DOTALL)
        open(os.path.join(dstdir,fn),"w").write(svg)
        if parts[1] in SIDEBAR: count_sb += 1
        else: count_in += 1
print(f"Sidebar (neutral): {count_sb} icons  |  Interior (accent): {count_in} icons")
