#!/usr/bin/env python3
"""Genera sounds/chrono-done.wav: el aviso de fin del temporizador.

POR QUÉ UN WAV GENERADO Y NO UN FICHERO DE SONIDO DEL SISTEMA:
el tema de sonidos de freedesktop está en casi todas las distros, pero no en
todas, y su `bell.oga` es un ding genérico. Aquí el sonido es parte de la shell:
mismo criterio que con los iconos (Phosphor) o el tipo de letra, se trae lo que
la shell necesita en vez de mendigar del sistema. Además así el fichero lleva su
generador encima y se puede volver a hacer si algún día cambia el timbre.

POR QUÉ `python3` Y SIN DEPENDENCIAS: `struct` y `math` son de la librería
estándar, así que esto se regenera en cualquier máquina con Python, sin instalar
nada. Ejecutar:

    python3 scripts/make-chime.py

y escribe sounds/chrono-done.wav (sobrescribe).

EL TIMBRE: dos notas, 880 Hz (La5) y 1318.51 Hz (Mi6), separadas 170 ms. No un
timbre de campana (con parciales inarmónicos, tipo 2.76x) sino casi seno puro con
un segundo armónico flojo: un "cristal", que se oye por encima de la música sin
crujir. Una sola nota más grave suena a teléfono; tres ya es una fanfarria. Dos,
una quinta, es lo que se oye en el tiempo justo al que se mira la burbuja.

La envolvente es un ataque de 3 ms y una caída exponencial (tau 0.30 s), con un
fundido final lineal: cortar una cola exponencial en seco hace un clic, que en un
sistema de aviso es justo lo que no quieres.
"""

import math
import struct
import wave
from pathlib import Path

RATE = 22050          # suficiente para 1.3 kHz y la mitad de tamaño que 44.1
NOTES = (
    (880.00, 0.000, 0.300),   # (frecuencia, arranque en s, tau de caída en s)
    (1318.51, 0.170, 0.340),  # Mi6: una quinta por encima
)
ATTACK = 0.003         # s de rampa de entrada
DURATION = 0.90        # s totales
FADE = 0.08            # s de fundido final (mata el clic del corte)
PEAK = 0.70            # 0.70 = -3.1 dBFS: se oye por encima de la música sin
                       # ser molesto
OUT = Path(__file__).resolve().parent.parent / "sounds" / "chrono-done.wav"


def sample(t: float) -> float:
    """Suma de las notas en el instante t (0 fuera de cada nota)."""
    out = 0.0
    for freq, start, tau in NOTES:
        if t < start:
            continue
        u = t - start
        env = math.exp(-u / tau)
        if u < ATTACK:
            env *= u / ATTACK            # rampa de ataque, para que no chasquee
        out += env * (
            math.sin(2 * math.pi * freq * u)              # fundamental
            + 0.28 * math.sin(2 * math.pi * 2 * freq * u)  # segundo flojo: cristal
            + 0.07 * math.sin(2 * math.pi * 3 * freq * u)  # un pelo de brillo
        )
    return out


def main() -> None:
    total = int(RATE * DURATION)
    raw = [sample(i / RATE) for i in range(total)]

    # Fundido final: la cola exponencial se corta en seco y eso se oye.
    fade_n = int(RATE * FADE)
    for i in range(fade_n):
        raw[total - fade_n + i] *= 1.0 - i / fade_n

    # Normalizar al pico pedido, o en silencio si el cálculo no cuadra.
    top = max(abs(v) for v in raw)
    scale = PEAK / top if top > 0 else 0.0

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", max(-32768, min(32767, round(v * scale * 32767))))
            for v in raw
        ))

    print("{}  ({:.1f} kB, {:.2f} s, {} Hz mono)".format(
        OUT, OUT.stat().st_size / 1024, DURATION, RATE))
    print("pico = {:.3f} ({:.1f} dBFS)".format(
        PEAK, 20 * math.log10(PEAK)))


if __name__ == "__main__":
    main()
