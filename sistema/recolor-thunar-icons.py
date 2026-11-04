import os, shutil, re

SRC = "/usr/share/icons/Papirus-Dark"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Uniform")
TARGET_DIRS = {"places", "devices", "actions"}

# Clean dst
if os.path.exists(DST):
    shutil.rmtree(DST)
os.makedirs(DST)

# index.theme: inherit Papirus-Dark, directories = all sizes for the 3 contexts
sizes = ["16x16","22x22","24x24","32x32","48x48","64x64"]
dirs_lines = []
sections = []
for sz in sizes:
    for ctx in ["places","devices","actions"]:
        d = f"{sz}/{ctx}"
        dirs_lines.append(d)
        sections.append(f"""[{d}]
Size={sz.split('x')[0]}
Context={ctx.capitalize()}
Type=Scalable
""")

idx = f"""[Icon Theme]
Name=Papirus-Uniform
Comment=Papirus recoloreado: todos los iconos de places/devices/actions en un solo tono (ColorScheme-Text)
Inherits=Papirus-Dark
Directories={",".join(dirs_lines)}

""" + "\n".join(sections) + "\n"
with open(os.path.join(DST,"index.theme"),"w") as f:
    f.write(idx)

count=0
for root,_,files in os.walk(SRC):
    rel = os.path.relpath(root, SRC)
    parts = rel.split(os.sep)
    if len(parts) < 2 or parts[1] not in TARGET_DIRS:
        continue
    # only standard sizes
    if parts[0] not in sizes:
        continue
    dstdir = os.path.join(DST, rel)
    os.makedirs(dstdir, exist_ok=True)
    for fn in files:
        if not fn.endswith(".svg"):
            continue
        srcpath = os.path.join(root, fn)
        dstpath = os.path.join(dstdir, fn)
        svg = open(srcpath).read()
        svg = re.sub(r'ColorScheme-(Highlight|NeutralText|PositiveText|NegativeText)', 'ColorScheme-Text', svg)
        svg = re.sub(r'(<style[^>]*>)(.*?)(</style>)',
                     r'\1\n   .ColorScheme-Text { color:#dfdfdf; }\n  \3',
                     svg, count=1, flags=re.DOTALL)
        open(dstpath,"w").write(svg)
        count+=1

print(f"Overrode {count} icon files")
