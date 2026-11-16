#!/usr/bin/env python3
"""nm-set-psk.py <nombre_conexion>

Guarda la clave WPA-PSK de una conexión de NetworkManager usando libnm, SIN
pasarla por la línea de órdenes (evita que aparezca en /proc/<pid>/cmdline).

La clave se lee de la variable de entorno QSPW (no de argv). Sale 0 si se
guardó, != 0 si falló.
"""
import os
import sys

try:
    import gi
    gi.require_version("NM", "1.0")
    from gi.repository import NM
except Exception as e:
    sys.stderr.write("no se pudo cargar libnm: %s\n" % e)
    sys.exit(1)


def main():
    if len(sys.argv) != 2:
        sys.stderr.write("uso: nm-set-psk.py <nombre_conexion>\n")
        return 2
    name = sys.argv[1]
    password = os.environ.get("QSPW", "")
    if password == "":
        sys.stderr.write("QSPW no definida o vacia\n")
        return 2

    client = NM.Client.new(None)
    conn = None
    for c in client.get_connections():
        if c.get_id() == name:
            conn = c
            break
    if conn is None:
        sys.stderr.write("conexion no encontrada: %s\n" % name)
        return 1

    s = conn.get_setting_wireless_security()
    if s is None:
        sys.stderr.write("la conexion no es Wi-Fi con seguridad\n")
        return 1

    try:
        s.set_property("psk", password)
        s.set_property("psk-flags", 0)
        conn.commit_changes(True, None)
    except Exception as e:
        sys.stderr.write("error al guardar la clave: %s\n" % e)
        return 1

    # Verificar
    s2 = conn.get_setting_wireless_security()
    if s2.get_psk() != password:
        sys.stderr.write("la clave no se persistio\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())