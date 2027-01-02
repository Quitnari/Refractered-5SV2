<div align="center">
  <img src="assets/logo.gif" width="200" alt="Refractered">
  <h1>Refractered-5SV2</h1>
</div>

Un sistema que se arma sus propios programas. Le das unos ejemplos (o un cuerpo para mover) y busca la regla: escribe módulos, un verificador decide si se pueden ejecutar, los prueba, pregunta lo que le falta saber, y guarda lo que aprendió para usarlo en lo que sigue.

Todo eso (arranque, búsqueda, verificador, memoria) está en ensamblador, adentro de la imagen de un disco, para una máquina virtual de 32 bits muy chica. El programa anfitrión solo le da teclado, pantalla y disco. La misma imagen arranca en una PC sin sistema operativo.

## Estado actual: tk77 (2027-01-01)

La versión vigente es el **modo teclado**: [`teclado/sistema_teclado/`](teclado/sistema_teclado/README.md).

| qué hace | medido con tareas que no se usaron para ajustar nada |
|---|---|
| **Un robot que vive solo**: no sabe qué hace cada botón ni qué es cada cosa; lo descubre, se carga, abre puertas y pasa de casa en casa | 7,21 casas en 1500 botones, en mundos que no había visto; al azar, 0,03 (tk75) |
| **Lo mismo, con motores**: cada botón lleva una fuerza, nada sale justo, el piso cambia; descubre qué mueve cada uno y cuánto | 7,38 casas en 1500 acciones; al azar, 0,03 (tk76) |
| **Lo mismo, sin decirle dónde está**: se ubica con lo que cree que anduvo y lo que ve, en el mapa que él mismo hace | 4,74 casas en 1500 acciones; al azar, 0,00 (tk77) |
| Aprende una cuenta de 1 a 3 datos con 5 ejemplos, y pregunta el resto | 29 de 30 tareas, unas 6 preguntas (tk67) |
| Aprende una cuenta con una lista (total, promedio, horas extra...) | 140 de 150, ninguna equivocada; armadas al azar, 178 de 200 (tk72) |
| Lo mismo con dos casos ("si el total pasa de 100, 10% menos") | 190 de 200, 1 equivocada (tk73; tk72 hacía 5) |
| Junta lo que sabe en cuentas más grandes (`total = alquiler + luz`) | 16 de 16 escritas; 13 de 14 armadas con ejemplos solos (tk68) |
| Un robot aprende a moverse probando, aunque mida con error | 956 de 960 metas (tk70) |
| Un robot que patina, lleva envión, se cansa o gasta la batería, aunque mida con error: se acuerda de lo que hizo | 534 de 560 metas a la primera, y llega a 558 (tk74; tk73 hacía 155) |
| Un robot con dos motores, en un cuarto, y le cambian una rueda sin avisar | 2380 de 2400 metas (tk71) |

- Se corrige usándolo: "no", y cuánto tenía que dar. Si algo cambió, se da cuenta y lo aprende de nuevo.
- Lo que no le sale queda pendiente: practica solo, y vuelve a probar cuando aprende algo nuevo.
- **En una PC real se probó tk76** (2027-01-01): arranca del pendrive, aprende, recuerda después de apagar, se actualiza sin olvidar, y el robot con motores vive igual que en el simulador. tk77, por ahora, en el simulador y en QEMU.

Qué cambió en cada versión: [`CHANGELOG.md`](CHANGELOG.md).

## Probarlo

Hace falta `gcc` y `python3`.

```bash
cd teclado/sistema_teclado
./probar.sh                      # la lista de demostraciones
./probar.sh vida                 # un robot que vive solo, para mirar (Enter termina) ; ./probar.sh vida 107: con motores ; ./probar.sh vida 210: sin decirle dónde está
./probar.sh recuerda             # otra (la primera vez arma el simulador y el disco)

cp disco_teclado.img mi_memoria.img
./maquina_k mi_memoria.img       # para usarlo: lo que aprende queda en ese archivo
```

Cómo se usa, los límites, y cómo llevarlo a un pendrive: [`teclado/sistema_teclado/README.md`](teclado/sistema_teclado/README.md).

## Carpetas

| carpeta | qué tiene |
|---|---|
| `teclado/sistema_teclado/` | la versión vigente: el kernel, su ensamblador, el simulador, las demostraciones y el banco de tareas |
| `teclado/teclado_hw_x86/` | el arranque para PC (BIOS) de la versión vigente: la máquina sin sistema operativo |
| `teclado/prueba_qemu_memoria/` | pruebas de la memoria en QEMU |
| `hardware_x86/` | ese mismo arranque, como estaba en tk25: para v6, v6.2 y MODO=1 |
| `v6/` | la línea sin teclado: resuelve 21 misiones fijas y después inventa las suyas |
| `v7/`, `emu.py`, `ensam.py`, `maquina.c` | la línea anterior del kernel, con su emulador y su ensamblador |
| `prototipo_directo/` | un prototipo en Python: primero mirar los datos, después construir |

Con la bandera `TECLADO` apagada, el kernel vigente da una imagen idéntica byte a byte a la de v6.2: cada versión lo controla.

## Licencia

Ver [`LICENSE`](LICENSE).
