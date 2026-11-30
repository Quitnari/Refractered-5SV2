# Refractered-5-C-2

Máquina virtual de 32 bits sin lógica en el anfitrión. Bootloader, verificador de módulos, sintetizador evolutivo, biblioteca y persistencia en disco corren en ensamblador dentro de la imagen.

## Archivos

- `emu.py` — Emulador en Python (CPU + disco DMA + consola + `CLOCK`).
- `maquina.c` — Mismo emulador en C.
- `ensam.py` — Ensamblador de dos pasadas.
- `v7/kernel7t.asm` — Código fuente del kernel.
- `v7/disco-o.img` — Imagen compilada.

## Uso

Cada ejecución escribe el estado guardado sobre el archivo `.img` pasado por argumento; usar una copia para conservar el original.

### Con C

```bash
gcc -O2 -o maquina maquina.c
cp v7/disco-o.img disco.img
./maquina disco.img --max-pasos 3000000000
```

### Con Python

```bash
cp v7/disco-o.img disco.img
python3 emu.py disco.img
```

Volver a ejecutar sobre `disco.img` reanuda desde el último estado guardado.

## Compilar imagen desde el fuente

```bash
python3 ensam.py v7/kernel7t.asm disco_nuevo.img
python3 ensam.py v7/kernel7t.asm disco_inv.img -D MIS_INICIO=21
python3 ensam.py v7/kernel7t.asm disco_seed.img -D SEED0=123456789
```
