import os, shutil, re

SRC = "/usr/share/icons/Papirus-Dark"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Uniform")

# Read accent color from matugen gtk.css
accent = "#fbb0d7"
try:
    css = open(os.path.expanduser("~/.config/gtk-3.0/gtk.css")).read()
    m = re.search(r'@define-color\s+accent\s+([#0-9a-fA-F]+)', css)
    if m:
        accent = m.group(1)
except Exception:
    pass
print("Using accent color:", accent)

TARGET = {"places","devices","actions"}
SIZES = ["16x16","22x22","24x24","32x32","48x48","64x64"]

if os.path.exists(DST): shutil.rmtree(DST)
os.makedirs(DST)

dirs_lines = [f"{sz}/{ctx}" for sz in SIZES for ctx in ["places","devices","actions"]]
sections = []
for sz in SIZES:
    for ctx in ["places","devices","actions"]:
        sections.append(f"[{sz}/{ctx}]\nSize={sz.split('x')[0]}\nContext={ctx.capitalize()}\nType=Scalable\n")
idx = f"""[Icon Theme]
Name=Papirus-Uniform
Comment=Papirus recoloreado al color de acento de matugen ({accent})
Inherits=Papirus-Dark
Directories={",".join(dirs_lines)}

""" + "\n".join(sections)
open(os.path.join(DST,"index.theme"),"w").write(idx)

count=0
for root,_,files in os.walk(SRC):
    rel = os.path.relpath(root, SRC)
    parts = rel.split(os.sep)
    if len(parts)<2 or parts[1] not in TARGET or parts[0] not in SIZES:
        continue
    dstdir = os.path.join(DST, rel)
    os.makedirs(dstdir, exist_ok=True)
    for fn in files:
        if not fn.endswith(".svg"): continue
        svg = open(os.path.join(root,fn)).read()
        svg = re.sub(r'ColorScheme-(Highlight|NeutralText|PositiveText|NegativeText)', 'ColorScheme-Text', svg)
        svg = re.sub(r'(<style[^>]*>)(.*?)(</style>)',
                     r'\1\n   .ColorScheme-Text { color:'+accent+r'; }\n  \3',
                     svg, count=1, flags=re.DOTALL)
        open(os.path.join(dstdir,fn),"w").write(svg)
        count+=1
print(f"Overrode {count} icons to {accent}")
