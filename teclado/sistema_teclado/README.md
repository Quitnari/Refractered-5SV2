# Modo teclado: le enseñás con ejemplos, y él arma el programa

Versión tk77 (2027-01-01). Qué cambió en cada una, con sus mediciones: [`CHANGELOG.md`](CHANGELOG.md).

## Probarlo

Hacen falta `gcc` y `python3`.

```bash
./probar.sh                 # la lista de demostraciones
./probar.sh vida            # un robot que vive solo, para mirar ; sigue donde quedó la última vez
./probar.sh condicion       # otra (la primera vez arma el simulador y el disco)
```

Para usarlo:

```bash
gcc -O2 -o maquina_k maquina.c
python3 ensamblador.py kernel.asm disco_teclado.img -D TECLADO=1
cp disco_teclado.img mi_memoria.img
./maquina_k mi_memoria.img
```

Usá siempre el mismo archivo: ahí queda lo que aprende. Se escribe en el momento, así que con Ctrl-C no se pierde lo que ya dijo `[guardada]`. Para que olvide todo, volvé a copiar `disco_teclado.img`.

## Qué se le contesta a la primera pregunta

| escribís | qué hace |
|---|---|
| `1`, `2` o `3` | le das ejemplos con esa cantidad de datos (los datos, y al final lo que da) y busca la cuenta. Con cosas ya aprendidas, también `4`, `5` o `6`: busca con cuáles se arma |
| `lista` | lo mismo, y cada ejemplo es una lista del largo que sea |
| un nombre (`alquiler`) | si lo sabe, lo usa; si no, pide que se lo enseñes y queda con ese nombre |
| `total = alquiler + luz` | junta lo que sabe, con `+ - * /`, paréntesis y números; si le falta una parte, la pide |
| `-alquiler` | lo olvida |
| `robot` | mueve un cuerpo hasta donde le digan, y aprende solo cómo responde. Con un número, un mundo inventado; con Enter, el cuerpo lo ponés vos |
| `vida` | un robot que vive solo, para mirar. Con un número, un mundo inventado (desde el 100, con motores; desde el 200, sin decirle dónde está); con Enter, el cuerpo lo ponés vos |
| `0` | muestra lo que le salió practicando solo |

Mientras aprende, pregunta: **Enter** = está bien; un número = lo que tenía que dar; **n** = no sé. Con cinco ejemplos alcanza: el resto lo pregunta él.

Mientras lo usás: **no** = lo último estaba mal; pide cuánto tenía que dar, y lo corrige. Enter vacío = terminar.

## Un ejemplo

```
Cuantas entradas tiene tu problema (1, 2 o 3 ; o lista)? compra
... Cuantas entradas tiene (1, 2 o 3)? lista
Ejemplo 1 (la lista, y al final la salida ; Enter vacio = listo): 30 25 55
Ejemplo 2 (la lista, y al final la salida ; Enter vacio = listo): 80 50 117
...
con 22 78 me da 90. Esta bien? (Enter = si; si no, la salida correcta; n = no se): 100
Encontre una regla:
   y = si suma < 101: suma ; si no: 9*suma/10 (para arriba)
...
[guardada: compra]
```

## Un robot que vive solo

`./probar.sh vida` (o `vida` en la primera pregunta, y un número). Hace falta una ventana de 80 columnas por 25 renglones.

Nadie le dice qué hace cada botón, qué es cada cosa ni qué hay que hacer. Arriba se ve la casa (en gris, lo que todavía no vio), lo que quiere, y para eso qué le hace falta. Abajo, lo que sabe de sus botones y lo que sabe hacer. `C` es el cargador, `S` la salida a otra casa, `+` una puerta, `k` una llave, `o` una roca, `p` un pico, `M` una máquina, `m` un mineral, `~` agua, `@` un portal. Él no lo sabe: para él son números.

Mientras vive se lo puede molestar: `b` le cambia dos botones, `c` le mueve el cargador, `p` le pone una pared, `n` lo lleva a otra casa. En los mundos con motores, `f` le cambia el piso; en los que no sabe dónde está, `l` lo levanta y lo deja en otro lado. `+` y `-` cambian la rapidez. Enter termina, y queda guardado.

**Con motores** (del mundo 100 en adelante): cada botón lleva una fuerza, y nada sale justo. Primero prueba sus botones, hasta ver qué mueve cada uno; después, donde dice lo que sabe de ellos, se ve cuánta fuerza usa para un lugar o para un cuarto de vuelta.

**Sin decirle dónde está** (del mundo 200 en adelante): siente cuánto cree que anduvo y que giró, a cuánto tiene algo adelante y qué es. Se ubica solo, en el mapa que va haciendo. En la pantalla, verde es donde está y rosa donde cree que está; si coinciden se ve solo la verde.

Con otro cuerpo (Enter en vez del número): dice qué botón aprieta y espera ocho números: `x y rumbo distancia cosa batería lleva casa`. Rumbo: 0 norte, 1 este, 2 sur, 3 oeste. Distancia y cosa: a cuántos lugares tiene algo adelante, y qué es (1 a 15; cada cosa con su número). Lleva: el número de lo que lleva, o 0. Casa: cambia cuando cambia el lugar. Hasta 8 botones, en un espacio de 16 por 16.

Si a "Hasta que fuerza?" se le contesta un número, es un cuerpo con motores: dice botón y fuerza (`> 3 17 : `), y los números van en otras medidas: `x`, `y` y `distancia` en centímetros (cada lugar mide 10), y el rumbo en grados (0 norte, 90 este). Después pregunta si le van a decir dónde está. Si no (Enter), los números son siete: cuánto anduvo, en centímetros (con `-` si fue para atrás); cuánto giró, en grados (con `-` si fue a la izquierda); distancia, cosa, batería, lleva y casa. Al empezar tiene que estar derecho, en el medio de un lugar.

## Qué encuentra

- **Con 1 a 3 datos:** sumas y productos con constantes, polinomios, potencias, restos, máximos y mínimos, topes, porcentajes, tarifas por tramos, "si pasa de tanto", bucles (factorial, 1+2+...+x), y tablas que se repiten. Si no le alcanza, arma métodos propios.
- **Con una lista:** qué se junta (suma, cuántos, mayor, menor, promedio, primero, último, producto), de cuáles (los que pasan de tanto, los pares, los que suben, los primeros...), dos cuentas juntas, dos casos según una condición ("si el total pasa de 100, 10% menos"), y 0 si da menos que 0. Cada cuenta puede llevar su número ("35 por día y 3 por kilómetro").
- **Un robot:** cuánto avanza con cada fuerza (y cuánto tiempo, o con dos motores), aunque mida con error. Con una perilla, también si depende de lo que hizo antes: patina, lleva envión, se cansa, se le va la batería, arrastra.
- **Lo que ya sabe es una pieza más:** reconoce una cuenta que ya aprendió aunque los datos vengan en otro orden, la usa adentro de otras, y si solo cambian los números le sale con menos ejemplos.
- **Se da cuenta** si un ejemplo está mal escrito, si los números son medidas con error, y si algo cambió desde la última vez.

## Límites

- Números de 0 a 59999, sin negativos. Hasta 20 ejemplos. Listas de hasta 15 números.
- Los bucles cuentan hasta 15 (el verificador no acepta más): no pregunta más allá de ahí, y si se lo pedís, avisa que puede estar mal.
- El robot recuerda 15 fuerzas desde que descansó; después tiene que descansar otra vez. Con fuerza y tiempo, o con dos motores, todavía no aprende lo que depende de lo que hizo antes.
- Recuerda hasta 16 nombres. Lleno, avisa: hay que olvidar alguno.
- **Con listas no le salen** el segundo más grande, cuántos distintos hay, tres casos o más, ni contestar con otra lista (ordenar, filtrar).
- Una regla puede dar bien todo lo que se le preguntó y estar mal en otro lado. En las mediciones con listas pasó entre 0 y 3 de cada 100 veces. Se corrige con "no".
- **El robot que vive solo** sabe de nacimiento dónde está, para dónde mira y a qué distancia tiene algo: lo que no sabe es qué hacen sus botones, qué es cada cosa ni qué conviene hacer. Las cosas no se mueven solas. Si algo depende de lo que no se ve (una máquina que a veces da una cosa y a veces otra), se puede trabar un rato; si no avanza, deja que se le acabe la batería, y le acomodan la casa.
- En una PC real se probó tk76. Lo que agrega tk77, en el simulador y en QEMU.
- Sin decirle dónde está (mundos desde el 200, o con un cuerpo de afuera), supone que las paredes caen en una cuadrícula de 10 cm. Donde peor anda: si patina, o si mide con mucho error. Si lo dejan en un lugar que no conoce, usa otro mapa hasta que lo recargan.

## En una PC, con un pendrive

El arranque está en [`../teclado_hw_x86/`](../teclado_hw_x86/README.md) (hacen falta `nasm` y `gcc -m32`); arranca por BIOS (Legacy/CSM), no por UEFI.

```bash
cd ../teclado_hw_x86
./build.sh "$PWD/../sistema_teclado/disco_teclado.img" "$PWD/arranque_teclado.img"
qemu-system-i386 -drive file=arranque_teclado.img,format=raw -m 32      # primero, en QEMU
```

`dd` borra lo que haya en el dispositivo: **mirá antes con `lsblk -d -o NAME,SIZE,TRAN,MODEL` cuál es el pendrive**, y que no esté montado. `sdX` es un ejemplo.

```bash
# la primera vez: todo
sudo dd if=arranque_teclado.img of=/dev/sdX bs=4M conv=fsync

# para actualizar sin borrar lo que aprendió: los dos
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 count=320
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 skip=472 seek=472 count=192
sync
```

## Cómo está hecho

| archivo | qué es |
|---|---|
| `kernel.asm` | todo el sistema |
| `ensamblador.py` | lo pasa a una imagen de disco (`--mapa` muestra dónde queda cada cosa) |
| `vida.c` | el robot que vive solo, en un C chico |
| `compilador.py` | pasa `vida.c` al ensamblador de la máquina; el resultado ya está adentro de `kernel.asm` |
| `maquina.c` | el simulador: la máquina de 32 bits, con teclado, pantalla y disco |
| `probar.sh` | las demostraciones, con las respuestas ya escritas |
| `banco_tareas_humanas.py` | 25 tareas: una persona simulada da 5 ejemplos, contesta lo que le preguntan, y prueba con datos que no se usaron. `python3 banco_tareas_humanas.py [semilla]` |
| `v6_2_a_teclado.diff` | la diferencia con el kernel de v6.2 |
| `SHA256SUMS` | para controlar los archivos |

- **Nada de lo que arma se ejecuta sin pasar por el verificador**: los módulos solo escriben en sus canales, saltan para adelante, y tienen a lo sumo un bucle con un tope demostrable. Al arrancar se prueba a sí mismo con 26 módulos, casi todos mal hechos a propósito.
- **El disco**, en sectores de 256 palabras: 0 a 127, el programa; 128 a 203, lo que aprende (con suma de control); 204 a 283, más programa, que se trae a memoria cuando hace falta; 300 a 317, la vida del robot; 320 a 341, otra parte del programa de `vida`.
- Con `TECLADO=0` (lo normal en v6.2) la imagen es idéntica byte a byte a la de v6.2, y con `MODO=1`, a la de v3.
- La máquina corta a los 2.000 millones de instrucciones seguidas sin que el programa ponga el reloj en cero.
