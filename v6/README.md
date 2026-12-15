# Sistema autónomo: versión estable v6 (2026-12-14)

Congelada a partir de v5 (`../sistema_v5_estable/`, sin cambios). `maquina.c`, `maquina.py` y `ensamblador.py` idénticos. Ejecutar siempre sobre una COPIA del disco.

## Construir y correr
    python3 ensamblador.py kernel.asm disco.img                                   # misiones 0..20 (modo 0)
    python3 ensamblador.py kernel.asm disco_inventor.img -D MIS_INICIO=21         # modo inventor
    python3 ensamblador.py kernel.asm disco_interactivo.img -D MODO=1 -D NMIS=8 -D MAX_GEN=40
    python3 ensamblador.py kernel.asm disco_interactivo_sin_pista.img -D MODO=1 -D NMIS=8 -D MAX_GEN=40 -D PISTA_BOTON=0
    gcc -O2 -o maquina_c maquina.c && cp disco.img /tmp/d.img && ./maquina_c /tmp/d.img
Scripts en `pruebas/` (esperan `/tmp/maquina_c`, se ejecutan desde la carpeta con `ensamblador.py`): `rid.py`, `runc.py`, `metr.py`, `inv.py`, `mkmis.py`, `cmp5.py` (compara dos kernels en las mismas semillas).

## Qué cambia respecto de v5 (solo MODO=0; MODO=1 idéntico a v3)
- Descarte rápido SIN pérdida en `probar_candidato`: primero se calcula el error del peor candidato del top y se pasa como cota (`V_ELIM`) a `eval_rango`, que corta cuando el error parcial (siempre creciente) ya no puede entrar al top. El resultado es el mismo; solo se evalúan menos ejemplos. En MODO=1 `probar_candidato` queda como en v3.

## Tamaños
MODO=0: 13.199 palabras (52 sectores). MODO=1: 11.714 (46 sectores).

## Medido
- Acertijos 130/130; originales 152/160; 22/22 autotests (3 arranques); FIRST 10/10 y LAST 10/10.
- Velocidad: en las mismas semillas se cumplen más misiones por arranque. Inventadas (10 semillas): desde `MIS_INICIO=21` 232/306 intentadas (76%; v5: 194/260, v4: 246/319); tras 0..20 137/183 (75%; v5: 85/115, v4: 140/183). El throughput de v4 se recupera.
- `P_RLIB`: tras 3 arranques seguidos 18 de 18 piezas.

## Límites conocidos
- Estencilas, operadores y semillas puestos a mano.
- `P_RLIB` se llena en corridas largas (18 de 18 tras 3 arranques) y descarta piezas nuevas sin aviso.
- Bucle filtrado x <= 7; `MGEN` con nin <= 3; ALLPAIRS con 3 entradas.
- Heredados de v3: MODO=1 con 2 memorias y 3 sensores.
