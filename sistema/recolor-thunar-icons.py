import os, shutil, re, glob

SRC = "/usr/share/icons/Papirus-Dark"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Uniform")
NAMES = [
  "user-home","user-desktop","user-trash","folder","folder-home","folder-documents",
  "folder-download","folder-music","folder-pictures","folder-videos","folder-remote",
  "folder-network","folder-bookmark","network-workgroup","computer","drive-harddisk",
  "drive-harddisk-system","drive-removable-media","media-optical",
  "document-open-recent","folder-open",
]

# Clean dst
if os.path.exists(DST):
    shutil.rmtree(DST)
os.makedirs(DST)

# Copy index.theme template
idx = """[Icon Theme]
Name=Papirus-Uniform
Comment=Papirus con iconos de barra lateral unificados (ColorScheme-Text)
Inherits=Papirus-Dark
Directories=16x16/places,16x16/devices,16x16/actions,22x22/places,22x22/devices,24x24/places,24x24/devices,32x32/places,32x32/devices,48x48/places,48x48/devices,64x64/places,64x64/devices

[16x16/places]
Size=16
Context=Places
Type=Scalable

[16x16/devices]
Size=16
Context=Devices
Type=Scalable

[16x16/actions]
Size=16
Context=Actions
Type=Scalable

[22x22/places]
Size=22
Context=Places
Type=Scalable

[22x22/devices]
Size=22
Context=Devices
Type=Scalable

[24x24/places]
Size=24
Context=Places
Type=Scalable

[24x24/devices]
Size=24
Context=Devices
Type=Scalable

[32x32/places]
Size=32
Context=Places
Type=Scalable

[32x32/devices]
Size=32
Context=Devices
Type=Scalable

[48x48/places]
Size=48
Context=Places
Type=Scalable

[48x48/devices]
Size=48
Context=Devices
Type=Scalable

[64x64/places]
Size=64
Context=Places
Type=Scalable

[64x64/devices]
Size=64
Context=Devices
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
            rel = os.path.relpath(root, SRC)  # e.g. 16x16/places
            dstdir = os.path.join(DST, rel)
            os.makedirs(dstdir, exist_ok=True)
            dstpath = os.path.join(dstdir, fn)
            with open(srcpath) as f:
                svg = f.read()
            # Unify: all ColorScheme-* classes -> ColorScheme-Text
            svg = re.sub(r'ColorScheme-(Highlight|NeutralText|PositiveText|NegativeText)', 'ColorScheme-Text', svg)
            # Limpia el bloque <style>: deja una sola definicion de ColorScheme-Text
            # (si no, las reglas duplicadas se pisan y el icono sale del ultimo color).
            svg = re.sub(r'(<style[^>]*>)(.*?)(</style>)',
                         r'\1\n   .ColorScheme-Text { color:#dfdfdf; }\n  \3',
                         svg, count=1, flags=re.DOTALL)
            with open(dstpath,"w") as f:
                f.write(svg)
            count+=1

print(f"Overrode {count} icon files")
