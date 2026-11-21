---
description: Revisión profunda con varios agentes en paralelo
agent: orquestador
---

Haz una revisión profunda de $ARGUMENTS en tres fases estrictamente secuenciales:

1. Revisión en paralelo y solo lectura: lanza `reviewer` y `security` a la vez. No edites nada en esta fase.
2. Corrección en serie: sintetiza los hallazgos por severidad y arregla solo los críticos que sean seguros de corregir. No edites archivos que otro agente esté revisando.
3. Verificación: lanza `tests` sobre el código ya corregido.

Reporta qué arreglaste, qué quedó pendiente y el resultado de los tests.
