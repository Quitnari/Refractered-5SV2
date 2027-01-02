# Teclado para la máquina (dispositivo 0xFF40)

Primer paso para que el sistema reciba entradas reales. NO toca las versiones congeladas (v3–v6.2): son copias modificadas.

## Contrato
- `LD rX, r0, 0xFF40` (KEY) devuelve la siguiente tecla pulsada (ASCII) o **0 si no hay ninguna**. No bloquea.
- `LD rX, r0, 0xFF41` (KEY_WAIT) **espera** hasta que haya una tecla y cuenta como UN solo paso del reloj (en el hardware duerme dentro de la BIOS, INT 16h AH=0). Devuelve 0 solo si se cierra la entrada del simulador. Es lo que hay que usar para esperar a una persona: un bucle sobre KEY gastaría el presupuesto de pasos (CLOCK) en segundos.
- Las dos comparten Enter = 10, Backspace = 8; teclas especiales: KEY da 0, KEY_WAIT las ignora. - Es un dispositivo NUEVO: los kernels existentes nunca lo leen, así que se comportan igual.

## Qué cambió
- `maquina.c` (simulador): lee el teclado desde la entrada estándar sin bloquear, o desde `--teclas "texto"` (reproducible para pruebas).
- `boot2.asm` (etapa 2): el puente protegido<->real entiende la orden 0xFE = "dame una tecla" y la pide a la BIOS con INT 16h (así funciona con teclado USB en modo legado). Resultado en 0x7112.
- `hw.c`: `LD` de 0xFF40 llama a ese puente (Enter 13 -> 10).
- `eco.asm`: programa de prueba (usa KEY_WAIT). Escribe lo que tecleás. `q` apaga.

## Probado
- Simulador: `./maquina_k eco.img --teclas "hola mundo!q"` y por pipe.
- QEMU (BIOS real de QEMU, teclas enviadas con `sendkey`): eco correcto, Enter, `!` y `q` -> `[FIN]`.
- Regresión del hardware con la etapa 2 nueva: disco de acertijos y disco interactivo v6.2, salida y disco final idénticos a `maquina_c` (300 M pasos).
- Ajustes por auditoría: el simulador vacía `stdout` antes de esperar (un prompt sin salto de línea se ve) y convierte 13 en 10; en VGA el código 8 (Backspace) retrocede el cursor, así que el kernel puede borrar con `8, 32, 8`. El kernel debe ignorar códigos >= 128 y quedarse con 8, 10, 32..126.
- Espera bloqueante: con tope de 2000 pasos (simulador) y de 3000 pasos (hardware en QEMU) el eco esperó varios segundos las teclas y terminó bien.
- Probado en una PC real, con tk75 (2027-01-01).

## Probar
En QEMU con ventana (para teclear): `qemu-system-i386 -drive file=arranque_eco_teclado.img,format=raw -m 32`
En PC real: grabar `arranque_eco_teclado.img` en un pendrive DEDICADO (mismo procedimiento que antes, siempre confirmando el dispositivo con `lsblk -d -o NAME,SIZE,TRAN,MODEL`), arrancar en modo Legacy/CSM.
Compilar: `gcc -O2 -o maquina_k maquina.c`; `python3 ensamblador.py eco.asm eco.img`; `./build.sh eco.img salida.img` (necesita nasm, gcc -m32).
Limitación: `maquina.py` (Python) no tiene el teclado.

## Nota (eco en terminal)
En el simulador, si la entrada es una terminal, se apaga el eco de la terminal y el modo por líneas (cada tecla llega al instante y el programa hace su propio eco, con Backspace) y se restaura todo al salir. Antes cada línea tecleada aparecía dos veces. Hay que recompilar `maquina_k` (`gcc -O2 -o maquina_k maquina.c`).

## Nota (terminal, Ctrl-C y Ctrl-D)
El simulador cambia el modo de la terminal solo cuando el programa pide una tecla (los kernels que no usan teclado no la tocan). Se restaura al salir, con Ctrl-C/kill (manejador de SIGINT/SIGTERM/SIGHUP) y con cierre normal. Ctrl-D se toma como fin de la entrada. Si alguna vez la terminal queda rara: `reset` o `stty sane`.

## CLOCK se puede poner en cero (tk63, 2026-12-27)
`ST rX, r0, 0xFF30` (escribir en CLOCK, con cualquier valor) vuelve a cero la cuenta de instrucciones, y con ella el límite de 2000 millones por arranque (`MAXP`, `--max-pasos`). Leer CLOCK sigue igual.
- Para qué: que el modo teclado pueda seguir practicando con un problema pendiente sin tener que reiniciar la PC. El límite sigue protegiendo de un programa colgado: si no escribe en CLOCK, se corta igual que antes.
- `hw.c` y `maquina.c`: un caso más cada uno. Los programas que no escriben en 0xFF30 (v3 a v6.2, eco y el modo teclado hasta tk62) se comportan igual: antes esa escritura se ignoraba.
- El simulador informa y corta con la cuenta desde la última vez que se puso en cero.
- Probado en el simulador y en QEMU con BIOS. Probado en una PC real, con tk75 (2027-01-01).

## La máquina, dos veces más rápida (tk65, 2026-12-27)
`hw.c` y `maquina.c` ejecutan lo mismo que antes, instrucción por instrucción y paso por paso, en menos de la mitad del tiempo.
- Antes, cada vez que ejecutaba una palabra la separaba de nuevo (qué instrucción es, qué registros, qué número) y elegía qué hacer con un `switch`. Ahora la separa **una sola vez** y la deja lista en una tabla (`sep[]`), con la dirección del código que la ejecuta.
- **Si se escribe en una dirección que ya estaba separada** (el kernel se modifica a sí mismo, o se lee un sector del disco encima), esa palabra se separa de nuevo la próxima vez.
- Lo que se escribe en `r0` va a un registro de más (`r[16]`) que nadie lee: `r0` sigue siendo siempre 0.
- La tabla ocupa 0,8 MB arriba del primer megabyte (`.bss`, donde ya estaba la memoria de la máquina).
- Medido: una búsqueda larga, 18,3 → 8,1 segundos en el simulador; `hw.c`, compilado como programa de 32 bits, 21,1 → 10,7.
- El contrato no cambia: mismos dispositivos, mismo límite de pasos (`MAXP`), mismos mensajes. Probado en una PC real, con tk75 (2027-01-01).

## La pantalla y la espera (tk75, 2027-01-01)
Para que el modo `vida` se pueda mirar. Cambia `hw.c` (y el simulador, `../sistema_teclado/maquina.c`):
- Consola (0xFF10): escribir **12** vuelve arriba a la izquierda sin borrar; **16 a 31** cambian el color de lo que sigue (16 + 0 negro, 1 rojo, 2 verde, 3 amarillo, 4 azul, 5 violeta, 6 celeste, 7 normal; 8 a 15, los mismos más claros).
- **0xFF32 (ESPERA)**: escribir espera esas milésimas de segundo, hasta 10000. En la PC las cuenta con el reloj de la placa (canal 0 del 8254, leído, sin interrupciones).
- Se dibujan también █ ░ · ▲ ► ▼ ◄.
- Los programas de antes no usan ninguno de esos valores: hacen lo mismo. Probado en una PC real, con tk75 (2027-01-01).

**Actualizar un pendrive sin borrar lo aprendido** (ahora también está la vida del robot, en los sectores 300 a 316 de la máquina): los dos pedazos son `count=320`, y `skip=472 seek=472 count=192`.

## La rayita que parpadea, y la PC real (tk76, 2027-01-01)
- **tk75 anduvo en una PC real** (2027-01-01, desde un pendrive, con INT 13h): las 26 comprobaciones, aprender y recordar después de apagar, y `vida` en colores, con las pantallas iguales a las del simulador.
- El cursor de la BIOS quedaba quieto arriba de una letra. Ahora `hw.c` lo maneja (registros 0x0A, 0x0B, 0x0E y 0x0F del 6845): se ve donde va la próxima letra mientras espera que escriban, y se esconde cuando se dibuja desde arriba (12 en la consola).
- La vida del robot ocupa ahora los sectores 300 a 317. Para actualizar un pendrive sirven los mismos dos pedazos: `count=320`, y `skip=472 seek=472 count=192`.

## Actualizar un pendrive: ahora son tres pedazos (tk77, 2027-01-01)
- **tk76 anduvo en una PC real** (2027-01-01): actualizado con los dos pedazos, siguió todo lo aprendido, y `vida 107` muestra lo mismo que el simulador.
- En tk77 el programa ocupa también los sectores 320 a 341 de la máquina, después de la vida del robot. Para actualizar sin borrar lo aprendido: `count=320` ; `skip=472 seek=472 count=192` ; `skip=704 seek=704 count=44`.
- `hw.c` no cambia.
