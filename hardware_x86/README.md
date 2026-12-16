# hardware_x86: la máquina corriendo directo sobre un PC (BIOS/CSM)

Un solo arranque para todas las versiones: v6, v6.2, MODO=1 (v3) y el modo teclado (tk25).

- `boot.asm`: sector de arranque (modo real, lee por LBA o CHS con reintentos).
- `boot2.asm`: segunda etapa; puente modo protegido <-> modo real. Entiende la orden 0xFE/0xFD = "dame una tecla" (INT 16h) para el teclado.
- `hw.c`: la máquina en C sin sistema operativo (consola serie + VGA, disco por INT 13h, teclado 0xFF40/0xFF41, apagado ACPI).
- `link.ld`, `build.sh`: construcción.

Construir: `./build.sh disco_vm.img salida.img [max_pasos]` (necesita nasm y gcc -m32).
Probar en QEMU: `qemu-system-i386 -drive file=salida.img,format=raw,if=ide -serial stdio -m 32`

## Qué ensamblador usar
- Kernels v6 / v6.2 / MODO=1: `v6/ensamblador.py`.
- Kernel del modo teclado: `teclado/sistema_teclado/ensamblador.py` (admite `.if/.else/.endif` y `-D`).
- `ensam.py` de la raíz es solo para `v7/` (línea anterior).
Se corren desde su propia carpeta.

## Pruebas (2026-12-16)
Con el arranque unificado en QEMU, 300 M de pasos: disco de acertijos, disco interactivo v6.2 y MODO=1 (v3) dan salida y disco final idénticos a `maquina_c`. Eco de teclado y tk25 probados en QEMU; tk25 también en PC real.
Atención: al correr, el sistema escribe su estado en el dispositivo de arranque; usar un pendrive dedicado.
