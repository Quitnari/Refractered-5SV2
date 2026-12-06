<div align="center">
  <img src="assets/logo.gif" width="200" alt="Refractered">
  <h1>Refractered-5SV2</h1>
</div>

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

## Estructura del ASM (`v7/kernel7t.asm`)

- **ISA (32 bits):** `[op:8][rd:4][rs:4][imm:16]`. 16 registros (`r0=0`, `r1..r7` uso libre de módulos, `r8..r15` reservados para el kernel, `lr=r14`, `sp=r15`).
- **Memoria (65536 palabras):**
  - `0x0000` (sector 0): cargador (`boot`).
  - `0x0100..0x3FFF` (sectores 1..63): código del kernel, `TESTS` y `MISIONES`.
  - `0x4000` (`VARS`): variables volátiles.
  - `0x4100` (`CH`): 8 canales (`c0..c7`; entrada desde `c0`, salida en `c7`).
  - `0x4200..0x43FF`: buffers de propuesta, respaldo (`BACKUP`) y mejor estado (`BESTC`).
  - `0x4400` (`PERS`): 1024 palabras persistentes (sectores `128..131` en disco).
  - `0xFF00..0xFF30`: E/S mapeada (`DISK_*`, `CON_OUT`, `POWER`, `CLOCK`).
- **Componentes:**
  - `verificar` + `autotest`: validación estática de módulos (escritura solo en `c1..c7`, sin tocar `r0`/`r8..r15`, saltos adelante o bucle único con cota `<= 15`, fin en `RET`; 22 casos al arranque).
  - `evaluar` / `validar_prueba`: aptitud en entrenamiento y validación en prueba separada.
  - `proponer` / `voraz_multi` / `buscar_pares`: cadenas, selectores, bucles acotados, combinación de biblioteca y búsqueda de pares.
  - `podar` / `biblioteca_guardar`: limpieza de slots sobrantes de atrás hacia adelante y almacenamiento de piezas (16 huecos).
  - `generar_mision`: síntesis de misiones nuevas (niveles 1..3) tras completar o agotar las 21 fijas.
