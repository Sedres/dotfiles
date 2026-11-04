import os, shutil, re

SRC = "/usr/share/icons/Papirus-Dark"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Uniform")
NAMES = ["user-home","go-home","document-open-recent","folder-home"]

if os.path.exists(DST):
    shutil.rmtree(DST)
os.makedirs(DST)

idx = """[Icon Theme]
Name=Papirus-Uniform
Comment=Papirus con Home y Recientes recoloreados (ColorScheme-Text)
Inherits=Papirus-Dark
Directories=16x16/places,16x16/actions,22x22/places,22x22/actions,24x24/places,24x24/actions,32x32/places,32x32/actions,48x48/places,48x48/actions,64x64/places,64x64/actions

[16x16/places]
Size=16
Context=Places
Type=Scalable

[16x16/actions]
Size=16
Context=Actions
Type=Scalable

[22x22/places]
Size=22
Context=Places
Type=Scalable

[22x22/actions]
Size=22
Context=Actions
Type=Scalable

[24x24/places]
Size=24
Context=Places
Type=Scalable

[24x24/actions]
Size=24
Context=Actions
Type=Scalable

[32x32/places]
Size=32
Context=Places
Type=Scalable

[32x32/actions]
Size=32
Context=Actions
Type=Scalable

[48x48/places]
Size=48
Context=Places
Type=Scalable

[48x48/actions]
Size=48
Context=Actions
Type=Scalable

[64x64/places]
Size=64
Context=Places
Type=Scalable

[64x64/actions]
Size=64
Context=Actions
Type=Scalable
"""
with open(os.path.join(DST,"index.theme"),"w") as f:
    f.write(idx)

count=0
for name in NAMES:
    for root,_,files in os.walk(SRC):
        for fn in files:
            if fn != name+".svg":
                continue
            srcpath = os.path.join(root,fn)
            rel = os.path.relpath(root, SRC)
            dstdir = os.path.join(DST, rel)
            os.makedirs(dstdir, exist_ok=True)
            svg = open(srcpath).read()
            svg = re.sub(r'ColorScheme-(Highlight|NeutralText|PositiveText|NegativeText)', 'ColorScheme-Text', svg)
            svg = re.sub(r'(<style[^>]*>)(.*?)(</style>)',
                         r'\1\n   .ColorScheme-Text { color:#dfdfdf; }\n  \3',
                         svg, count=1, flags=re.DOTALL)
            open(os.path.join(dstdir,fn),"w").write(svg)
            count+=1
print(f"Overrode {count} icon files")
