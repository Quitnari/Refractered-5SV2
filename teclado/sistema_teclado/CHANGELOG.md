# Qué cambió en cada versión del modo teclado

La más nueva, primero. Cómo se usa y qué límites tiene hoy: `README.md`. Lo que dice cada versión valía en ese momento.

## tk77: nadie le dice dónde está (2027-01-01)
Hasta ahora, en `vida`, el robot recibía en cada paso en qué lugar estaba y para dónde miraba. Un robot común no lo sabe. **Ahora puede no saberlo, y se ubica solo, con el mapa que él mismo va haciendo.** `./probar.sh vida 210` (del mundo 200 en adelante).

Siente cuatro cosas, y ninguna justa: cuánto cree que anduvo, cuánto cree que giró (cada robot tiene su propio error, hasta 4 y 3 por ciento, y además un poco al azar), a cuánto tiene algo derecho adelante, y qué es. En la pantalla, **verde es donde está, y rosa donde cree que está**.

- **135 suposiciones a la vez, cada una con su propio mapa.** Cada suposición se mueve como se movió él, con un poco de error distinto; las que no explican lo que ve se van, y las que lo explican se repiten. Con un solo mapa para todas, un error de rumbo al principio lo ensuciaba y no se recuperaba más: pasaba 1,0 casas en 1200 acciones. Ese fue el paso importante.
- **Aprende cuánto se equivoca.** Al nacer da casi dos vueltas, a pasos grandes: si al volver a mirar lo mismo no coincide, es que gira más o menos de lo que mide.
- **Si lo levantan y lo dejan en otro lado** (`l`), nadie le avisa. Cuando ve cosas que ninguna suposición explica, da una vuelta mirando y busca en su mapa dónde se ve todo eso. Si no es ningún lugar que conozca, empieza otro mapa, y guarda el de antes: vuelve a usarlo cuando lo recargan, porque ahí lo ponen donde empezó.
- **Mira distinto.** Torcido unos grados, de lejos ya no ve derecho por el pasillo: se endereza más, se acerca para mirar, y si lo que tiene adelante no es lo que dice su mapa, primero se pone en el medio.
- **Para un cuerpo de afuera**: `vida`, Enter, cuántos botones, hasta qué fuerza, y ahora pregunta `Me vas a decir donde estoy?`. Con Enter, los números son siete: cuánto anduvo (con `-` si fue para atrás), cuánto giró (con `-` si fue a la izquierda), distancia, cosa, batería, lleva, casa.

En mundos que no había visto (banco BJ, escrito antes; 7 clases, 120 vidas de cada una, 1500 acciones):

| | casas que pasa | vidas sin pasar ninguna | se queda sin batería |
|---|---|---|---|
| avanza, y gira para los dos lados (`comun`) | 6,46 | 1 de 120 | 1,5 |
| gira para un solo lado (`un_lado`) | 5,30 | 1 de 120 | 2,1 |
| a veces patina, y si empuja contra algo cree que anduvo (`patina`) | 3,60 | 0 de 120 | 3,6 |
| cada 250 a 400 acciones lo levantan y lo dejan en otro lado (`levantan`) | 4,15 | 1 de 120 | 3,5 |
| máquinas en cadena (con algo que no se ve) (`fabrica`) | 5,10 | 0 de 120 | 1,6 |
| el motor falla 8 de cada 100 veces (`torpe`) | 5,18 | 0 de 120 | 1,6 |
| el doble de error en todo (`ruido`) | 3,40 | 3 de 120 | 3,7 |
| **todas** | **4,74** | **6 de 840** | |
| al azar | 0,00 | 840 de 840 | |

Diciéndole dónde está, con los mismos cuerpos, 7,62.

**También mejora con motores y posición.** "El botón 7 ya no hace lo de antes" salía sin que nadie hubiera tocado nada (se vio en la PC real). Había dos causas: un motor que con mucha fuerza da más de media vuelta parecía girar para el otro lado (unas 11 veces por vida; ahora 0), y creía demasiado rápido que un botón había cambiado (ahora la mitad de veces). Además decía el número que usa la mente, y no el del botón. Y si un motor chocaba sin darse cuenta, anotaba que con esa fuerza no anda: esos ceros falsos ahora se van. En el banco de tk76, de 7,38 a 7,62 casas; en semillas nuevas, de 7,51 a 7,69.

**Actualizar un pendrive**: ahora son tres pedazos, porque el programa creció: `count=320` ; `skip=472 seek=472 count=192` ; `skip=704 seek=704 count=44`. Lo aprendido y la vida guardada siguen (también la de tk76).

`./probar.sh vida 210` y `ubica`. Pendiente de prueba en PC real.

## tk76: el robot que vive solo, con motores (2027-01-01)
Hasta ahora, en `vida`, un botón era un lugar justo o un cuarto de vuelta justo. Un robot de verdad no anda así: a cada motor se le da una **fuerza**, no arranca con poca, no da siempre lo mismo, y el piso cuenta. **Ahora el cuerpo puede ser así, y tampoco se lo explica nadie.** `./probar.sh vida 107` (del mundo 100 en adelante, con motores).

```
  UN ROBOT QUE VIVE SOLO   mundo 107   casa 1   botones apretados: 101
...                                 aprieta 3 con fuerza 17
                                    quiere ver que hay mas alla
Lo que sabe de sus botones
2 usa lo que tiene adelante
3 avanza: con 17, un lugar
4 gira a la izquierda: con 63, 90
7 gira a la derecha: con 42, 90
```

- **Primero prueba sus botones**, unos 16, cada vez con más fuerza, hasta ver qué mueve cada uno. Siente centímetros y grados.
- **Aprende cuánto da cada fuerza** mientras vive, y no en una práctica aparte: recuerda las últimas 12 de cada motor, y para lo que quiere busca entre las dos más cercanas. Con lo que le sale, corrige.
- **La mente es la misma.** El cuerpo le da tres movimientos (un lugar adelante, derecha, izquierda) y se ocupa de que salgan: si quedó corrido para un costado, apunta en diagonal al medio; si se pasó, vuelve.
- **Si le cambian el piso** (`f`), lo que recordaba se corre todo junto. **Si le cambian un motor de botón** (`b`), nota que no se mueve, lo busca en los otros, y se lleva lo que sabía de ese motor: le cuesta unas 7 acciones.
- **Para un cuerpo de afuera**: `vida`, Enter, cuántos botones, hasta qué fuerza. Dice `> 3 17 : ` y espera `x y` (centímetros) `rumbo` (grados) `distancia` (centímetros) `cosa batería lleva casa`. Con Enter en la fuerza, los botones de antes.

En mundos que el kernel no trae (banco BI, escrito antes; 7 clases, 40 vidas de cada una, 1500 acciones):

| | casas que pasa | vidas sin pasar ninguna | se queda sin batería |
|---|---|---|---|
| avanza, y gira para los dos lados (`comun`) | 8,15 | 0 de 40 | 1,1 |
| gira para un solo lado (`un_lado`) | 6,75 | 0 de 40 | 1,3 |
| portales (`portal`) | 9,07 | 0 de 40 | 2,4 |
| máquinas en cadena (con algo que no se ve) (`fabrica`) | 6,17 | 0 de 40 | 1,3 |
| el motor falla 8 de cada 100 veces (`torpe`) | 6,00 | 0 de 40 | 1,7 |
| de la acción 500 a la 900, el piso resbala (`piso`) | 7,92 | 0 de 40 | 1,1 |
| el doble de error (`ruido`) | 7,58 | 0 de 40 | 1,1 |
| **todas** | **7,38** | **0 de 280** | |
| al azar | 0,03 | 273 de 280 | |

Con botones justos, tk75 pasaba 7,21 en sus mundos.

**La casa sin salida.** El usuario dejó tk75 andando en su PC y, a los 44.679 botones, lo encontró trabado en la casa 114: la llave que hacía falta estaba encerrada detrás de la puerta que abría. No era el robot: era el que arma las casas, que a veces mandaba un portal una pieza más allá, o lo ponía tapando un paso. Arreglado, y revisadas 126.630 casas: todas tienen solución (en tk75, 11 de 5.940 no tenían).

**Las vidas largas.** Mirando eso apareció algo peor: cuando se le llenaba la memoria, lo primero que olvidaba era que los portales llevan a otro lado. Con 45.000 botones, en tk75 quedaban trabados 68 de 99, con 100,5 casas pasadas. Ahora, al llenarse, primero se va lo repetido: **174,8 casas, y 0 de 99 trabados**; con motores, 176,4, y 1 de 99.

**La PC real.** tk75 anduvo en una PC de verdad (2027-01-01): las fotos de la pantalla son iguales a las del simulador. La rayita de la BIOS quedaba quieta arriba de una letra: ahora muestra dónde se escribe, y en `vida` se esconde (`hw.c`).

Fuera de la parte de `vida` cambia una sola palabra del kernel (cuántos sectores carga), así que todo lo demás hace lo mismo. Con botones justos, `vida` da lo mismo que tk75 en las 320 vidas de su banco. La vida guardada por tk75 sigue. Para actualizar un pendrive, los mismos dos `dd` de tk75.

`./probar.sh vida 107` y `motores`. Pendiente de prueba en PC real.

## tk75: un robot que vive solo (2027-01-01)
Hasta ahora siempre había que traerle el problema. **Ahora hay un modo en el que nadie escribe nada**: se mira. Se entra escribiendo `vida`, o con `./probar.sh vida`.

```
  UN ROBOT QUE VIVE SOLO   mundo 7   casa 4   botones apretados: 700
████████████████████████████████    bateria ███████░░░░░░░ 51
██· · · · · ██· · · ██· · · · ██    lleva   k
██· · · · · + · · · ██· ▼ · · ██
██· · · · · ██· · · ██· · · · ██    quiere ver que hay mas alla
██· · · · · ██· · · ██· · · · ██      para eso: abrir +
...
Lo que sabe de sus botones          Lo que sabe hacer
3 avanza                            cargarse = ir a C, boton 5
5 usa cosas                         abrir + = conseguir k, ir a +, boton 5
6 gira a la derecha                 hacer p = conseguir m, ir a M, boton 5
```

- **No sabe qué hace cada botón, ni qué es cada cosa, ni qué hay que hacer.** Recibe ocho números (dónde está, para dónde mira, a qué distancia tiene algo y qué es, la batería, qué lleva, en qué casa está) y aprieta botones.
- **Saca las leyes**: de todo lo que le pasó, se queda con las reglas más cortas que lo explican ("este botón avanza si no hay nada adelante"; "este, delante de esto y llevando aquello, lo abre"). Cada cosa que espera la compara con lo que pasa.
- **Elige qué hacer**: mirar lo que no vio, probar lo que todavía no entiende (primero las cosas y los botones que nunca hicieron nada), cargarse, o irse a otra casa cuando ya no queda nada que le interese.
- **Lo que aprende sirve para lo que sigue, por su nombre**: para abrir necesita la llave, para la llave tiene que ir hasta ella, y si algo tapa el camino, primero lo saca. Son hasta 10 niveles, y se arman solos con lo que sabe.
- **La primera vez se queda sin batería.** Ahí aprende qué es eso, y después se carga a tiempo.
- **Se lo puede molestar** mientras vive: `b` le cambia dos botones, `c` le mueve el cargador, `p` le pone una pared, `n` lo lleva a otra casa. No se le avisa. Si un botón hace otra cosa, se da cuenta porque es más corto decir "cambió" que explicarlo con las leyes de antes.
- **Sigue otro día** donde quedó (sectores 300 a 316 del disco, con suma de control).
- **Sirve para otro cuerpo**: con Enter en vez de un número, dice `> 3 : ` y espera los ocho números. Del otro lado puede haber una persona, otro programa o un robot.

Con mundos que el kernel no trae (otro arquitecto, otros cuerpos, otras reglas; banco BH, 8 clases, 40 de cada una, escrito antes), 1500 botones cada vida:

| | casas que pasa | vidas sin pasar ninguna | botones para la 1ª casa | la 2ª | la 6ª | se queda sin batería |
|---|---|---|---|---|---|---|
| botones norte, sur, este y oeste (`grua`) | 9,4 | 0 de 40 | 103 | 120 | 160 | 1,0 |
| avanza, retrocede, y gira para un solo lado (`tanque`) | 6,0 | 0 de 40 | 152 | 187 | 246 | 1,1 |
| las cosas se usan chocándolas (`pisar`) | 6,8 | 0 de 40 | 131 | 180 | 228 | 1,0 |
| máquinas en cadena (con algo que no se ve) (`fabrica`) | 5,0 | 0 de 40 | 165 | 413 | 190 | 1,4 |
| portales (`portal`) | 8,3 | 0 de 40 | 155 | 183 | 176 | 2,4 |
| agua que se salta (`salto`) | 11,8 | 0 de 40 | 90 | 121 | 125 | 1,0 |
| los botones fallan 8 de cada 100 veces (`torpe`) | 5,1 | 0 de 40 | 170 | 267 | 230 | 1,6 |
| le cambian dos botones, dos veces (`cambia`) | 5,3 | 0 de 40 | 120 | 188 | 223 | 2,6 |
| **todas** | **7,21** | **0 de 320** | | | | |

**La bola de nieve.** Otra IA señaló que lo que aprende no se acumulaba. Medido: encima de algo aprendido solo probaba 24 números que le habíamos dado a mano, y una regla con nombre no servía como paso si no se la probaba antes. Arregladas las dos: en series donde cada cosa se hace sobre la anterior, llegaban al sexto piso 4 de 16; ahora, 14 de 16 (`./probar.sh pisos`).

**`vida.c` y `compilador.py`.** Esta parte está escrita en un C chico, y un compilador propio la pasa al ensamblador de la máquina. El mismo archivo se compila con `gcc`: las dos versiones hacen lo mismo, botón por botón, en 40 vidas.

**La máquina cambió** (`maquina.c` y `hw.c`): escribir 12 en la consola vuelve arriba a la izquierda, 16 a 31 cambian el color, y 0xFF32 espera unas milésimas. Los programas de antes andan igual.

**Ojo al actualizar un pendrive**: el segundo `dd` ahora lleva `count=192`, para no borrar la vida guardada:

```
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 count=320
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 skip=472 seek=472 count=192
```

**Lo de antes, igual que en tk74:**
- 101 archivos de resultados (cuentas, listas, robots con y sin error, con y sin memoria, misiones con nombre, 699 sesiones grabadas): letra por letra, salvo dos. Con 12 cosas aprendidas, las mismas 50 de 50, con 4,1 preguntas en vez de 4,0, y el doble de pasos (698 millones, un segundo): ahora lo que tiene nombre también sirve como paso, y lo prueba. Y en una de 10 cosas que cambiaron, hizo falta una corrección más.
- `probar.sh`: los 45 casos de antes, idénticos.
- QEMU con BIOS, 3 arranques sobre el mismo disco, con la pantalla igual a la del simulador: con tk74 aprende una cuenta; **actualicé el programa sin borrar lo aprendido** (los dos `dd`); con tk75 la sigue sabiendo, y vive 500 botones; otro día, sigue donde quedó. En vivo, los colores y la espera andan en la pantalla VGA.
- El verificador no cambió. La vida usa 9 palabras de pila.
- Con `TECLADO=0` da la misma imagen que v6.2, y con `MODO=1` la misma que v3.

`./probar.sh vida`, `vidas` y `pisos`. Pendiente de prueba en PC real.

## tk74: un robot que se acuerda de lo que hizo, aunque mida con error (2026-12-31)
Hasta ahora, para el robot una fuerza avanzaba siempre lo mismo. Un cuerpo de verdad no es así: si venía fuerte patina, lleva envión, se cansa, se le va la batería, o las primeras veces rinde menos. Y además nada sale justo. **Nadie se lo dice: lo descubre, y lo aprende.**

```
Con pocos ejemplos puede ser casualidad: con 2 me da 20. Esta bien? ...: > 2 : 14
...
(lo que avanzo depende de lo que hice antes: aprendo con todo lo que hice)
Encontre una regla:
   y = si anterior < 20: 7*ultimo ; si no: 7*ultimo - 20
con 7 18 30 45 60 30 4 4 2 52 37 58 me da 386
> 58 : 386
```

- **Lo que hizo es una lista**: las fuerzas, desde la última vez que descansó. Lo aprende con el motor de "las horas extra", con tres cuentas más: `anterior`, `suma(anteriores)` y `avance anterior`.
- **Con error**: si midiendo la misma fuerza da distinto, busca la regla más corta contando también lo que se aparta cada ejemplo: `y = (57*ultimo + 17*anterior)/10`, `con 30 58 me da 381 (mas o menos 3)`. Así no confunde error con memoria, ni memoria con error.
- **Cuándo se fija**: si no encuentra ninguna regla con la fuerza sola, si la misma fuerza avanza muy distinto, o si la regla que tiene falla. Lo hace callado, y solo cambia de idea si lo que explica es bastante más que lo que cuesta. Los robots sin memoria de los bancos viejos, con y sin error, hacen exactamente lo mismo que antes.
- **Pregunta haciendo**: dice cuánto espera avanzar, lo hace, y compara. Después, en cada meta, con cada movimiento ajusta los números.
- **Descansa**: recuerda 15 fuerzas. Cuando no entra otra, si dos veces seguidas no se movió, o si descansado queda bastante más cerca, pide `> descanso (dejame como al principio, y Enter) : `.
- Si algo cambia, prueba unas pocas y lo aprende de nuevo. Queda guardado como `avanzar`, igual que antes.
- **No depende de la escala**: la perilla puede llegar a 10, a 255 o a 1000, y lo que avanza, ser 100 o 20000.
- **Mundos inventados** para verlo: desde el 300 (envión, se cansa, patina, batería, arrastra), y desde el 400 los mismos con error.

**Con listas:**
- **Dos cuentas, cada una con su número**: `y = 35*cuantos + 3*suma`, `y = 20*mayor - 6*suma - 12`. Los números salen de tres ejemplos, y se comprueban con todos.
- **Y 0 si da menos**: `y = max(200 - 3*suma, 0)`. Antes de quedarse con una regla que puede dar menos que 0, pregunta por una de esas listas: `con 32 10 15 31 me da -64. Esta bien?`. Si es 0, aprende el piso.

**Medición** (semillas que nunca se habían corrido; "llegó": terminó tan cerca como permite el error):

| cuerpos que recuerdan | metas a la primera | llegó | a la primera, después de un cambio | otro día | pruebas |
|---|---|---|---|---|---|
| sin error (BC), tk73 | 158 de 560 | | 160 | 64 de 280 | 21,5 |
| **sin error (BC), tk74** | 543 de 560 | | 498 | 266 de 280 | 11,3 |
| con error (BE), tk73 | 149 de 480 | 191 | 151 | 65 de 240 | 22,9 |
| **con error (BE), tk74** | 471 de 480 | 480 | 413 | 226 de 240 | 13,0 |
| con error y números no redondos (BF), tk73 | 155 de 560 | 182 | 148 | 48 de 280 | 24,1 |
| **con error y números no redondos (BF), tk74** | 534 de 560 | 558 | 457 | 256 de 280 | 13,5 |
| en otras escalas (BG), tk73 | 64 de 280 | 94 | 57 | 25 de 140 | 21,5 |
| **en otras escalas (BG), tk74** | 233 de 280 | 267 | 193 | 113 de 140 | 12,9 |

| cosas con listas, dos cuentas con número | bien | equivocada | no la encuentra | preguntas |
|---|---|---|---|---|
| tk73 | 1 de 100 | 0 | 99 | 15,9 |
| **tk74** | 98 de 100 | 0 | 2 | 5,6 |

Las cosas con listas de tk72 y tk73 siguen igual (140 de 150, ninguna equivocada; 178 de 200, 6 equivocadas; con dos casos, 190 de 200, 1 equivocada).

**Lugar:** las listas ocupan 6257 palabras (sectores 213 a 237), y el primer bloque queda con 1352 libres. No cambian la máquina (`maquina.c`, `hw.c`), el verificador ni el ensamblador, ni lo que ya está guardado. Actualizar un pendrive sigue pidiendo dos `dd` (están en el README).

`./probar.sh recuerda` y `./probar.sh viatico` lo muestran.

## tk73: una lista con dos casos, y cinco arreglos (2026-12-31)
**"Si el total pasa de 100, 10% menos".** Con cinco ejemplos encuentra los dos casos, qué los separa y dónde está el corte; lo que falta, lo pregunta:

```
Ejemplo 1 (la lista, y al final la salida ; Enter vacio = listo): 30 25 55
Ejemplo 2 (la lista, y al final la salida ; Enter vacio = listo): 80 50 117
...
con 22 78 me da 90. Esta bien? (Enter = si; si no, la salida correcta; n = no se): 100
Encontre una regla:
   y = si suma < 101: suma ; si no: 9*suma/10 (para arriba)
```

- **Cómo busca**: junta explicaciones a medias (una cuenta que da algunos de los ejemplos). Cuando entre dos dan todos, busca una cuenta que separe los ejemplos que necesita cada una, y elige el corte más redondo que queda entre los dos.
- La condición y los dos casos pueden usar cualquiera de 17 cuentas (suma, cuántos, mayor, menor, promedio...), o "cuántos pasan de k" y "la suma de los que pasan de k", cada una con su k.
- **Pregunta justo en el corte**: una lista que da uno menos, y otra que da ese número. Si no tiene ninguna regla, pregunta algo parecido a los ejemplos que no puede explicar.
- **Cambió el descuento, o el corte**: "no", y cuánto tenía que dar. Si para explicar lo viejo y lo nuevo hace falta algo mucho más largo que lo que sabía, entiende que algo cambió, y pregunta de nuevo unas pocas.
- La regla ocupa cuatro módulos en vez de tres. Al volver del disco ya no se confía en el programa guardado: se arma de nuevo desde la regla, y pasa por el verificador.

**Medición** (semillas que nunca se habían corrido; bien = acierta 8 listas nuevas de 8, otro día):

| | bien | equivocada | no la encuentra | preguntas |
|---|---|---|---|---|
| tk72 | 5 de 200 | 4 | 191 | 15,8 |
| **tk73** | 190 de 200 | 1 | 9 | 10,3 |

De las 75 elegidas a mano (envío gratis, descuento por monto o por cantidad, recargo, aprueba, mínimo de compra...) salieron 74 de 75, y ninguna equivocada. Las de tk72 siguen igual (140 de 150, ninguna equivocada; al azar, 178 de 200, 6 equivocadas, y eran 5). Si después se le cambia un número, lo aprende de nuevo en 66 de 69.

**Lo que señaló otra revisión** (las cinco cosas eran ciertas):

- **El banco de 25 tareas medía mal**: 33 de sus 144 consultas eran ejemplos que ya había visto, y a las preguntas del sistema les contestaba cualquier cosa. Ahora la persona simulada da 5 ejemplos, contesta con la verdad, y prueba solo con datos que nadie usó: **25 de 25 tareas, y 720 de 720 datos nuevos, en 5 semillas**.
- **El factorial fallaba por culpa del banco**, no del sistema. Ahora sale.
- **Preguntaba donde sabe que puede fallar**: con un bucle, que cuenta hasta 15, proponía "con 16 me da 1"; o algo que no se puede contestar porque pasa de 59999. Ahora no sale de donde la regla vale.
- **Con Ctrl-C se perdía lo aprendido**: el simulador escribía el disco recién al terminar. Ahora cada sector va al archivo en el momento.
- **El README era largo y viejo.** Quedó corto, y la historia pasó a este archivo.

**Lugar:** las listas ocupan 4197 palabras (sectores 213 a 229). El primer bloque queda con 1953 palabras libres. No cambian la máquina para PC (`hw.c`), el verificador ni el ensamblador. Actualizar un pendrive sigue pidiendo dos `dd` (están en el README).

`./probar.sh condicion` lo muestra.

## tk72: cosas que se hacen con una lista (2026-12-31)
A "¿cuántas entradas tiene?" ahora se puede contestar `lista`. Se le escribe cada lista y, al final, lo que da:

```
Ejemplo 1 (la lista, y al final la salida ; Enter vacio = listo): 9 8 10 7 3
...
Encontre una regla:
   y = suma(lo que pasa de 8)
```

- **Las cuentas las arma él**, combinando qué se junta (suma, cuántos, mayor, menor, último, primero, producto), de cuáles (los que pasan de k, los pares, los que suben, los primeros k…) y qué se hace con cada uno. Cada una es un módulo que pasa por el verificador.
- Una regla es una o dos cuentas y algo para juntarlas: `suma/cuantos (redondeado)`, `suma + 8*cuantos`, `max(suma, 80)`.
- Pregunta la lista que mejor separa las reglas que quedan, y se da cuenta si un ejemplo está mal escrito.
- Queda guardada con su nombre, como las demás. Con "no" se la corrige.

**Medición** (semillas ciegas; bien = acierta 8 listas nuevas de 8, otro día):

| semillas ciegas | bien | equivocada | no la encuentra | preguntas |
|---|---|---|---|---|
| **AZ**: 30 cosas elegidas a mano | 140 de 150 | 0 | 10 | 4,7 |
| **BA**: 40 al azar, con una tabla de 21 cuentas fijas (la primera versión) | 93 de 200 | 9 | 98 | 9,5 |
| **BA**: 40 al azar, armando las cuentas con piezas (**tk72**) | 178 de 200 | 5 | 17 | 5,4 |

**Lugar:** el programa ahora sigue en los sectores 204 a 225, detrás de lo que se guarda. **Para actualizar un pendrive sin borrar lo aprendido hacen falta dos `dd`** (mirá antes con `lsblk` que sea el pendrive):

```
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 count=320
sudo dd if=arranque_teclado.img of=/dev/sdX bs=512 skip=472 seek=472
```

Primer bloque: quedan 2003 palabras libres de 16384. El verificador acepta una lectura más: un elemento de la lista, adentro del bucle y con su contador. El ensamblador tiene una directiva nueva, `.seccion`. No cambia la máquina.

`./probar.sh lista` lo muestra.

## tk71: un robot con dos motores, en un cuarto (2026-12-31)
Contestando `3` a "¿cuántas perillas?" (o con un mundo inventado desde el 200), el robot tiene dos ruedas, cada una con su motor, y no son iguales. Aprende solo tres misiones chicas, y cada una recién cuando le hace falta:

| misión | acción | qué aprende |
|---|---|---|
| `derecha` | el motor izquierdo solo | fuerza → grados |
| `izquierda` | el motor derecho solo | fuerza → grados |
| `adelante` | los dos | fuerza → pasos |

- Ir derecho no lo prueba: lo saca de las otras dos (lo que hace cada motor se suma), y después lo comprueba.
- La marca se la dicen una sola vez, con distancia y grados. Desde ahí lleva la cuenta él de dónde quedó.
- Si algo no sale como esperaba, prueba cada rueda sola, y aprende de nuevo la que cambió.

**Medición** (banco AY, escrito antes de implementar; todas corridas ciegas):

| 24 cuartos por semilla | llegó | después del cambio | otro día | acciones en la primera meta (aprende todo) | por meta, las otras siete | por meta después del cambio (las últimas cuatro) | en total (tanteando) |
|---|---|---|---|---|---|---|---|
| semilla 1 | 191 de 192 | 190 de 192 | 96 de 96 | 27,0 | 3,0 | 6,0 (3,2) | 2311 (3736) |
| semilla 2 | 192 de 192 | 190 de 192 | 96 de 96 | 25,0 | 2,9 | 6,0 (3,3) | 2237 (3745) |
| semilla 3 | 188 de 192 | 189 de 192 | 96 de 96 | 26,0 | 3,2 | 6,4 (3,1) | 2388 (3732) |
| semilla 4 | 189 de 192 | 191 de 192 | 96 de 96 | 27,0 | 3,0 | 6,6 (2,9) | 2427 (3586) |
| semilla 5 | 190 de 192 | 190 de 192 | 96 de 96 | 28,7 | 3,2 | 6,5 (3,1) | 2465 (3613) |
| **las cinco** | 950 de 960 | 950 de 960 | 480 de 480 | 26,7 | 3,1 | 6,3 (3,1) | 11828 (18412) |

**El ajuste con error** ahora también encuentra un motor que tarda en arrancar y además tiene un tope: `y = min(max(5*a/2 - 23, 0), 94)`.

**Memoria:** lo nuevo (1005 palabras) se trae del disco cuando se usa (sectores 100 a 103); la tabla de parejas se guarda en el 137. Primer bloque: 16382 de 16384 palabras. No cambia la máquina ni el ensamblador.

`./probar.sh robot4` y `./probar.sh cuarto` lo muestran.

## tk70: medir con error, y un arreglo en el verificador (2026-12-30)
Hasta ahora una regla tenía que dar justo con todos los ejemplos. Si son medidas (con una regla, un reloj, o un robot que nunca avanza lo mismo), ninguna da justo. Ahora, cuando ninguna sirve, busca la cuenta más sencilla que pasa cerca de todos y pregunta:

    Ninguna da justo.  Si tus numeros pueden errar un poco (hasta 2), hay una que pasa cerca.  La uso? (s = si ; Enter = no, son justos): s
    Encontre una regla:
       slot 0: deducida de los datos: y = 240 - 7*a
    con 24 me da 72. Esta bien? (...): 129
    24 -> 129 no va con los demas (me da 72).  Medilo de nuevo: 70

- Con Enter todo sigue como antes.
- Con `s`, tolera ese error al comprobar y al usar (`= 156 (mas o menos 2)`). Lo que parece mal medido, lo hace medir de nuevo.
- El robot se da cuenta solo: repite una prueba, y si no sale lo mismo, contesta que sí.
- Mundos inventados desde el número 100: miden con error.

**Medición** (banco AX, escrito antes de implementar; todas corridas ciegas):

| 24 mundos por semilla | mundos con las 8 metas bien elegidas | metas bien elegidas; llegó | pruebas antes de la primera | después del cambio, bien elegidas (las últimas cuatro); llegó | otro día, sin probar nada | acciones en total (tanteando) | pasos por mundo |
|---|---|---|---|---|---|---|---|
| semilla 1, tk69 | 1 de 24 | 8 de 192; 7 | 23,0 | 0 de 192 (0 de 96); 8 | 1 de 96 | 629 (2115) | 16725 M |
| semilla 1, tk70 | 21 de 24 | 186 de 192; 192 | 9,9 | 149 de 192 (88 de 96); 189 | 90 de 96 | 965 (2111) | 860 M |
| semillas 2 a 5, tk70 | 89 de 96 | 756 de 768; 764 | 10,4 | 645 de 768 (367 de 384); 766 | 372 de 384 | 3955 (8374) | 740 M |

| cosas medidas por una persona | aprendidas (las 8 consultas bien) | consultas bien otro día | preguntas |
|---|---|---|---|
| semilla 1, tk69 | 0 de 12 | 0 de 96 | 7,8 |
| semilla 1, tk70 | 12 de 12 | 96 de 96 | 4,5 |
| semillas 2 a 5, tk70 | 47 de 48 | 383 de 384 | 4,7 |

**Verificador**: dejaba pasar un bucle que no termina (un salto de adentro que cae justo en el `JNZ`, y se saltea la resta). Arreglado, con su caso en la autoprueba (son 23). Con 60 millones de códigos al azar, todo lo que acepta termina.

**Memoria:** lo nuevo (1056 palabras) se trae del disco cuando se usa (sectores 64, 68 y 92 a 94). Primer bloque: 16382 de 16384 palabras. No cambia la máquina, el ensamblador, ni el formato de lo que se guarda.

`./probar.sh vela` y `./probar.sh robot3` lo muestran.

## tk69: un robot que aprende probando (2026-12-30)
Escribiendo `robot` en la primera pregunta, ya no hace falta que nadie le enseñe: elige una fuerza, la prueba, mira cuánto avanzó, y arma la regla solo. Después le dan metas.

    Meta: a 477
    |....R.......................M...............................|
    = 477
    > 51 : 477
    |............................R...............................|
    (llegue)

- **Mundo inventado** (un número): cada número es un mundo distinto, con sus números escondidos. A mitad de camino le cambian el piso sin avisarle: se da cuenta y aprende de nuevo.
- **Mundo de verdad** (Enter): escribe lo que hace (`> 12 : `, o `> 12 3 : ` con fuerza y tiempo) y alguien le contesta cuánto avanzó. Puede ser una persona con un autito y una regla, o un programa.
- Lo que aprende queda guardado como `avanzar`: otro día ya sabe moverse, y sirve para las cuentas grandes (`ida_y_vuelta = avanzar(a) + avanzar(b)`).
- Aprende con lo mismo de siempre: el robot solo contesta las preguntas haciéndolas.

**Medición** (banco AW, escrito antes de implementar; la semilla 1 con el primer kernel es la corrida ciega):

| 24 mundos por semilla | mundos con las 8 metas de una | metas de una | pruebas antes de la primera meta | después del cambio, de una (las últimas cuatro) | otro día, sin probar nada | acciones en total (tanteando) | pasos por mundo |
|---|---|---|---|---|---|---|---|
| semilla 1, primera corrida (ciega) | 22 de 24 | 176 de 192 | 9,9 | 151 de 192 (85 de 96) | 86 de 96 | 784 (2252) | 2902 M |
| semilla 1, tk69 final | 24 de 24 | 192 de 192 | 9,0 | 170 de 192 (95 de 96) | 95 de 96 | 828 (2252) | 1760 M |
| semilla 2, tk69 final | 24 de 24 | 192 de 192 | 9,3 | 171 de 192 (96 de 96) | 96 de 96 | 836 (2256) | 3045 M |
| semillas 3, 4 y 5, tk69 final | 72 de 72 | 576 de 576 | 9,0 | 503 de 576 (287 de 288) | 287 de 288 | 2500 (6766) | 2600 M |

**Memoria:** lo nuevo (929 palabras) se trae del disco cuando se usa (sectores 87, 88 y 90 a 94, corre en 0xB400). Primer bloque: 16380 de 16384 palabras. No cambia la máquina ni el ensamblador.

`./probar.sh robot`, `./probar.sh robot2` (fuerza y tiempo) y `./probar.sh cuerpo` (el mundo de verdad) lo muestran.

## tk68: misiones grandes hechas de misiones chicas (2026-12-30)
Lo que sabe se junta escribiendo la cuenta con los nombres. Si le falta una parte, la pide y sigue:

    Cuantas entradas tiene tu problema (1, 2 o 3 ; o el nombre de algo que ya se hacer)? total = alquiler + luz
    Me falta luz. Ensename: Cuantas entradas tiene (1, 2 o 3)? 1
    ...
    total = alquiler(a, b) + luz(c)
    total (entradas: a b c ; Enter = terminar ; no = esta mal): 3 40 100
       alquiler(3, 40) = 1100 ; luz(100) = 745
    = 1845

- Cuentas con `+ - * /`, paréntesis, números y letras (`a`, `b`... son los datos): `fiesta = pizzas(a) + torta(a) + 500`, `factura = iva(alquiler + luz)`. Una grande puede ir adentro de otra.
- **"no"**: pregunta parte por parte, corrige la que falla y vuelve a la grande.
- **Se da cuenta de que algo cambió** (subió la luz): pregunta si lo de antes sigue igual, y si no, la aprende de nuevo.
- **Con ejemplos solos**: con 4 a 6 datos (contestar `5`) busca con qué se arma: `y = iva(alquiler(a, b) + luz(c) + d)`. Con 1 a 3 también, cuando lo de siempre no alcanza.
- Al terminar pregunta **"Otra cosa?"**: no hace falta apagar (Enter = apagar).
- Pregunta menos: la "segunda opinión" (tk65) comparaba de más, y hacía una pregunta que no hacía falta.
- En la PC real con teclado español: el `=` (que la BIOS lee como `)`), el `+` y el `-` también valen.

**Medición** (banco AV, escrito antes de implementar; la primera corrida es la ciega):
| | primera corrida (ciega) | tk68b |
|---|---|---|
| 1. 16 cuentas escritas con nombres, sabiendo las partes: al otro día, 5 consultas, todo bien | 16 de 16 | 16 de 16 |
| 2. 8 a las que les falta una parte o dos: pide justo esas; al otro día, todo bien | 8 de 8 | 8 de 8 |
| 3. 8 con algo mal (una chica que no mostraba todo, o la cuenta): la corrige usándola; al otro día, 6 consultas, todo bien | 7 de 8 (47 de 48 consultas) | 7 de 8 (47 de 48 consultas) |
| 4. 14 de 4 a 6 datos, con 7 ejemplos y nada más | 13 bien, 0 mal, 1 nada | 14 bien, 0 mal, 0 nada |
| 5. 10 que no se arman con lo que sabe (6 al azar): que no diga nada | 10 de 10 | 10 de 10 |
| 6. 14 mal escritas: lo dice, y lo de antes sigue andando | 14 de 14 | 14 de 14 |

**Memoria:** lo nuevo (3553 palabras) se trae del disco cuando hace falta (sectores 73 a 86, corre en 0x9000). Primer bloque: 16378 de 16384 palabras. No cambia la máquina ni el ensamblador.

`./probar.sh grande`, `./probar.sh cambio` y `./probar.sh armar` lo muestran.

## tk67: aprende la forma, no solo los números (2026-12-30)
Si le enseñaron una cuenta, otra parecida con otros números sale con menos ejemplos y menos preguntas: prueba primero las formas que ya conoce.

    (ya conozco esa forma: cambian los numeros)
    Encontre una regla:
       con estos pasos: b = 60*(a div 100) + a mod 100 ; c = (b + 40) div 60 ; d = (b + 40) mod 60
       y = 100*c + d + 100

- Una **forma** son los pasos de una regla del buscador de columnas, con los números libres. Las que aprende la persona van primero; después, 135 de fábrica: 131 que aprendió este mismo sistema resolviendo las tareas de los bancos viejos, y 4 puestas a mano.
- Se prueban con sus números, con uno distinto, y con dos. La forma ya no "cuesta": con 5 ejemplos suele alcanzar.
- Solo cuando pregunta él (menos de 9 ejemplos escritos). Con 9 o más, todo sigue igual.

**Medición** (banco AU, escrito antes de implementar; la primera corrida es la ciega, y después cambié dos controles):
| bien / mal / nada; preguntas y pasos por tarea | tk66 | tk67, primera corrida (ciega) | tk67 final |
|---|---|---|---|
| 30 tareas nuevas, 5 ejemplos escritos (30) | 27 / 0 / 3; 7,9; 4306 M | **29** / 0 / 1; 6,4; 2162 M | **29** / 0 / 1; 6,4; 2216 M |
| 12 familias: la primera, 5 ejemplos (12) | 10 / 1 / 1; 8,8; 4867 M | **11** / 1 / 0; 5,7; 1097 M | **11** / 1 / 0; 5,7; 1097 M |
| la segunda (otros números), 5 ejemplos (12) | 11 / 0 / 1; 10,7; 5421 M | **12** / 0 / 0; 6,1; 824 M | **12** / 0 / 0; 6,1; 823 M |
| la tercera (otros números), **3 ejemplos** (12) | 9 / 3 / 0; 12,1; 4533 M | **11** / 1 / 0; 7,8; 1382 M | **10** / 2 / 0; 8,3; 1619 M |
| las 50 del banco AS, con 12 cosas ya aprendidas (50) | 50 / 0 / 0; 6,2; 1388 M | 50 / 0 / 0; 4,8; 303 M | 50 / 0 / 0; 4,9; 309 M |
| la persona no contesta ninguna pregunta (15) | 5 / 1 / 9; 2,0; 490 M | **10** / 2 / 3; 2,0; 225 M | **10** / 1 / 4; 2,0; 245 M |
| una respuesta mal escrita (15) | 10 / 0 / 5; 11,3; 11613 M | 10 / 0 / 5; 10,6; 10748 M | 10 / 0 / 5; 10,5; 10754 M |
| salidas al azar, con 12 cosas aprendidas: que no diga nada (72) | 0 / 0 / 72; 9,0; 18839 M | 0 / 0 / 72; 9,0; 19812 M | 0 / 0 / 72; 9,0; 19812 M |

**Tamaño:** primer bloque 16379 de 16384 palabras (quedan 5); lo nuevo va en lugares libres (sectores 70 a 72, 89 y 95). Toca el arranque: lee 6 sectores más. No cambia lo que se guarda ni la máquina.

El ensamblador acepta `.org dirección, lugar`: código que en el disco va en un lugar y corre en otro. `./probar.sh forma` lo muestra.

## tk66: misiones con nombre: se enseñan una vez y se usan siempre (2026-12-29)
Hasta tk65, para usar una regla otro día había que volver a escribir ejemplos. Ahora se le pone un nombre, y alcanza con escribirlo:

    Se hacer: alquiler, cajas. (escribi el nombre y la uso ; con un - adelante la olvido)
    Cuantas entradas tiene tu problema (1, 2 o 3 ; o el nombre de algo que ya se hacer)? alquiler
    alquiler:
       slot 0: deducida de los datos: y = 5*b + 300*a
    alquiler (entradas ; Enter = terminar ; no = esta mal): 6 100
    = 2300

- El nombre se pregunta al terminar ("Como se llama?"), o se escribe al empezar: si no lo conoce, "No se hacer eso todavia. Ensename", y queda con ese nombre.
- **Aprende mientras se usa**: "no", y cuánto tenía que dar. Pregunta un poco cerca de donde falló, encuentra la regla que cumple todo, y la guarda con el mismo nombre. Si todavía no le sale, sigue con la de antes y se guarda los ejemplos nuevos.
- Si una entrada cae fuera de lo que mostraron los ejemplos, lo dice: "(fuera de lo que vi)".
- Con 5 ejemplos, dos preguntas más: la mitad de lo menor que se vio, y una con la entrada que **nunca fue la más grande** ("a - b" o la distancia entre los dos: `./probar.sh distancia`).
- Sirve para **cualquier clase de regla**, también las que no se podían recordar (topes, cruz, bucles).
- Hasta 16, en sectores del disco que nadie usaba (136 a 203), con suma de control: lo que se arruina no se usa.

**Medición** (banco AT, escrito antes de implementar; la primera corrida es la ciega, y después de verla agregué las dos preguntas):
| | tk65 (hay que volver a escribir 5 ejemplos) | tk66, primera corrida (ciega) | tk66 final |
|---|---|---|---|
| 1. 28 misiones: se enseñan un día y se usan otro (5 consultas): todo bien | 28 de 28; 25,2 números escritos y 2,9 preguntas | **26 de 28**; 9,5 números escritos (solo las consultas), ninguna pregunta | **28 de 28**; 9,5 números escritos (solo las consultas), ninguna pregunta |
| 2. la vida de 4 personas (18 días cada una, 6 misiones): usos bien, y números escritos por uso | 47 de 48; 19,0 | **47 de 48**; 4,7 | **48 de 48**; 4,7 |
| 3. lo que se enseñó no mostraba todo: la persona la corrige usándola; al día siguiente, todo bien | no se puede | **8 de 8** (48 de 48 consultas) | **8 de 8** (48 de 48 consultas) |
| 4. nombres raros / nombres parecidos que no existen |  | 8 de 8 / 5 de 5 no usa otra | 8 de 8 / 5 de 5 no usa otra |
| 5. 17 misiones: avisa, no rompe las otras, y olvida la que se le pide |  | sí | sí |

**Tamaño:** primer bloque 16373 de 16384 palabras (quedan 11); el código nuevo, 699 palabras en lugares libres de la zona de datos (0x4108 y 0x4230, sectores 65 a 67). Toca el disco y el arranque (lee 4 sectores más); no toca la máquina.

El ensamblador tiene una directiva nueva, `.tope`: si un bloque pasa de esa dirección, no ensambla.

`./probar.sh nombre` y `./probar.sh corrige` lo muestran.

## tk65: con 5 ejemplos alcanza, lo demás lo pregunta él (2026-12-27)
Hasta tk64 había que inventar y escribir de 9 a 14 ejemplos. Ahora alcanza con **5** (o 3 o 4, preguntando más): los que faltan los elige él, y casi siempre se contestan con Enter.

Por ejemplo, "50 más 8 cada 100 metros empezados", con 5 ejemplos escritos (`./probar.sh charla`):

    Con estos no me alcanza. Cuanto da con 2258? (n o Enter = no se): 234
    Encontre una regla:
       con estos pasos: b = a div 100
       y = 8*b + 58
    Con pocos ejemplos puede ser casualidad: con 2000 me da 218. Esta bien? (Enter = si; si no, la salida correcta; n = no se): 210
    Encontre una regla:
       con estos pasos: b = (a + 99) div 100
       y = 8*b + 50
    con 1201 me da 154. Esta bien? (...)
    con 1200 me da 146. Esta bien? (...)
    con 2048 me da 218. Esta bien? (...)
    ...
    (acerto entradas nuevas: creo que es esta)

- **Sin regla todavía**: "Con estos no me alcanza. Cuanto da con 37?". Hasta 14 ejemplos; si no sale, queda pendiente, como siempre.
- **Con una regla**: "con 37 me da 720. Esta bien?". Enter (o "si") = sí; un número = la salida correcta, y busca de nuevo; "n" = no sé, o esa entrada no existe.
- **Qué pregunta**: dónde no coincide con una regla rival; los bordes de la regla (donde pasa de caja, de hora o de tramo), de los dos lados; un poco más allá de lo que se vio; y entradas como las de los ejemplos, en los huecos más grandes.
- **Cuándo alcanza**: con 7 ejemplos o más en total, cuando acertó entradas que no había visto por 16 bits (unas 3 a 6). Antes de terminar busca una segunda opinión, callado; si hay otra regla que da distinto en algún lado, pregunta por esa entrada.
- Con una regla que ya conocía, solo un par de preguntas.
- **Con 9 ejemplos escritos o más todo sigue como antes.**

**La máquina, dos veces más rápida** (`maquina.c` y `hw.c`): cada palabra de programa se separa una sola vez y queda lista; si se escribe encima, se separa de nuevo. Mismos pasos, mismo contrato. Medido: una búsqueda larga, 18,3 → 8,1 segundos en el simulador; `hw.c`, compilado como programa de 32 bits, 21,1 → 10,7.

**Medición** (banco AS, escrito antes de implementar):

| bien / mal / nada | tk64 | tk65 |
|---|---|---|
| 30 tareas de todos los días, 5 ejemplos escritos | 17 / 1 / 12 | **30 / 0 / 0** |
| las mismas, 14 ejemplos escritos | 30 / 0 / 0 | **30 / 0 / 0** |
| 20 sencillas, 4 ejemplos escritos | 17 / 2 / 1 | **20 / 0 / 0** |
| 10 tareas, la persona no sabe contestar ninguna pregunta | 5 / 0 / 5 | **5 / 0 / 5** |
| 15 tareas, una respuesta mal escrita (tk64 casi no pregunta: es como la 1) | 8 / 1 / 6 | **11 / 0 / 4** |

- 699 sesiones contra tk64: las 662 con 9 ejemplos o más, idénticas letra por letra.

**Límites:** una regla casi igual a la de verdad puede pasar todas las preguntas; si los 5 ejemplos caen todos en un mismo tramo y el otro queda lejos, no se entera.

**Tamaño:** primer bloque 16360 de 16384 palabras (quedan 24); el código nuevo, 762 de 768, en un lugar que nadie usaba (0x6100, sectores 97 a 99). Cambian `kernel.asm`, `maquina.c`, `hw.c` y la imagen de arranque.

`./probar.sh pocos` y `./probar.sh charla` lo muestran. Los casos viejos con menos de 9 ejemplos (`doble`, `mayor`, `corregir`...) ahora contestan las preguntas.

## tk64: el ejemplo mal escrito, y topes en cuentas largas (2026-12-27)
Hasta tk63, un solo número mal escrito arruinaba todo: no encontraba nada, o encontraba una regla rebuscada que lo cumplía también. Ahora **se da cuenta y dice cuál es**:

    Ninguna regla cumple los 14, pero esta cumple 13:
       con estos pasos: b = (a + 99) div 100
       y = 8*b + 50
    El que no cumple: 2022 -> 228 (me da 218).
    Si esta mal escrito, escribilo de nuevo (entradas y salida) ; si esta bien, Enter vacio:

**Cómo.** El buscador de columnas recorre su lista mirando solo la mitad de los ejemplos, y después la otra mitad. Si hay uno mal escrito, alguna de las dos mitades está bien: de ahí sale la regla, y tiene que cumplir todos los demás menos uno. Vale con las mismas exigencias de siempre. También pregunta cuando ya encontró una regla, pero hay otra más corta que cumple todos menos uno. Y sirve para una corrección mal escrita.

**Topes y pisos sobre cuentas de varios pasos**, con la misma idea (tapando los que tienen la salida mayor o la menor):

    con estos pasos: d = (a + b - 1) div b ; f = c*d
    y = min(f, 900)

La regla con tope se guarda, se reconoce y se usa como paso de otras, como cualquiera.

**Dos preguntas nuevas:** por un múltiplo justo, cuando "cajas empezadas" y "cajas enteras + 1" dan lo mismo en todos los ejemplos; y por la entrada en que el buscador y la voraz no coinciden.

**Medición** (banco AR, escrito antes de implementar):

| bien / mal / nada | tk63 | tk64 |
|---|---|---|
| un ejemplo mal escrito (30 tareas) | 0 / 1 / 29 | 27 / 0 / 3 |
| las mismas, bien escritas | 28 / 1 / 1 | 29 / 0 / 1 |
| topes y pisos (20) | 5 / 0 / 15 | 18 / 0 / 2 |
| fuera de su alcance (20) y al azar (96) | | no señala a ninguno |
| ningún múltiplo exacto (8) | 4 / 4 / 0 | 7 / 1 / 0 |

- 699 sesiones contra tk63: ninguna regla ni respuesta cambia; en 10 pregunta por un ejemplo que está bien.

**Límites:** encuentra un ejemplo mal escrito, no dos, y con 9 ejemplos o más. Si la regla de verdad no está a su alcance, a veces pregunta por un ejemplo que está bien: se contesta Enter y sigue.

**Tamaño:** primer bloque 15308 → 16261 palabras (quedan 123); segundo, 5873 de 5888. No toca el arranque, el disco ni la máquina.

`./probar.sh malescrito` y `./probar.sh hasta` lo muestran.

## tk63: practicar solo (2026-12-27)
Lo que no puede resolver ya no se pierde: **lo guarda, sigue probando solo, y vuelve a probar cuando aprende algo nuevo**. Y lo que aprende pasa a ser **un paso nuevo** para armar reglas más largas.

    (no me sale: lo guardo como pendiente y sigo probando ; podes apagar cuando quieras) .......
    [queda pendiente: vuelvo a probar cuando aprenda algo nuevo, o si lo escribis con mas ejemplos]

Otro día, después de enseñarle otra cosa:

    [guardado: ahora tengo 1 regla(s) para usar como paso de otras]
    Practico con lo pendiente (podes apagar cuando quieras).
     - un problema de 1 entrada(s), 14 ejemplos (el primero: 555 -> 4603)
       me salio: la proxima vez contesta 0 a la primera pregunta y te lo muestro.

**El buscador de columnas.** Con pasos (partir un número, juntar dos, cambiar de base, "1 si es múltiplo de"...) arma columnas nuevas y mira si la salida es una suma de ellas. Recorre una lista de 290 esqueletos, de lo más corto a lo más largo (hasta 6 pasos), y puede cortar y seguir otro día.

    con estos pasos: c = 60*(a div 100) + a mod 100 ; d = b + c ; e = d div 60 ; f = d mod 60
    y = 100*e + f

**Cuándo acepta una regla.** Tiene que costar menos (en bits) que lo que explican los ejemplos, no tener pasos de más, y seguir en pie escondiendo cualquier par de ejemplos. Si hay otra que también cumple y da distinto, pregunta: "Probame con 136".

**Lo aprendido es un paso.** Cada regla confirmada entra en los esqueletos como un paso más, entera o su comienzo, sobre las columnas que sean, y sus números se prueban primero. Guarda 16.

**Pendientes.** Hasta 8, con sus ejemplos y por dónde iba la búsqueda. `0` en la primera pregunta: practica o muestra uno que ya salió. También sirve escribir el problema de nuevo, con los mismos ejemplos o con algunos más.

**Medición** (banco AQ, escrito antes de implementar):
| | tk62 | tk63 |
|---|---|---|
| 37 tareas nuevas, cada una con disco nuevo | 21 bien, 1 mal | **33 bien, 1 mal** |
| 10 más hondas (hasta 5 pasos) | 1 bien, 1 mal | **8 bien, 1 mal** |
| 16 que usan algo aprendido antes | 11 | **15** |
| 192 con salidas al azar: reglas inventadas por el buscador nuevo | – | **0** |

- 699 sesiones contra tk62: 666 con la misma regla y las mismas respuestas (cambian solo los avisos), 31 con las mismas respuestas por otro camino (21 de ellas, cadenas largas que ahora salen como una fórmula) y 2 que no tenían regla y ahora sí.
- QEMU con BIOS, 5 arranques sobre el mismo disco.

**Toca el arranque, el disco y la máquina** (nada probado en PC real):
- segundo bloque de programa, sectores 104 a 126, que lee `tk_iniciar`;
- 4 sectores más para lo que guarda (132 a 135);
- `maquina.c` y `hw.c`: escribir en CLOCK lo pone en cero, para seguir practicando sin reiniciar. Con la máquina de antes anda igual, pero practica solo con lo que queda de cada arranque.

**Límites:** las clases de paso y las listas se las dimos nosotros. No detecta un ejemplo mal escrito. No hace topes sobre cuentas de varios pasos. Una sesión sin regla tarda más (en el simulador, 20 a 40 segundos), y se puede apagar.

**Tamaño:** primer bloque 16353 → 15308 palabras (quedan 1076); segundo, 5841 de 5888.

`./probar.sh practica` lo muestra (tarda alrededor de un minuto).

## tk62: métodos propios (2026-12-26)
Hasta acá el sistema buscaba siempre con los métodos que le escribimos. Ahora, cuando ninguno sirve, **arma uno**, lo pone a prueba, y si la persona confirma la regla se lo guarda y lo vuelve a usar en otros problemas.

    arme un metodo nuevo: b = a mod 60 ; c = a div 60
    (lo puse a prueba: escondi los ejemplos de a uno y los adivino todos)
    slot 0: deducida de los datos: y = 100*c + b
    [guardado: ahora tengo 1 metodo(s) propio(s); este ya sirvio 1 vez(veces)]

**Qué es un método propio.** Una lista de 1 a 4 pasos que hacen columnas nuevas con las entradas (partir un número en k, quedarse con el cociente o con el resto, juntar dos columnas con suma, producto o resta) y, sobre esas columnas, los métodos baratos de siempre. Cada paso es un módulo común que pasa por `verificar`.

**La prueba.** Antes de aceptarlo esconde cada ejemplo, busca la regla con los demás y mira si adivina el escondido; tiene que adivinarlos todos (y también de a dos, si son cuentas exactas y hay 10 ejemplos o más). Pide 8 ejemplos o más (10 para condicionales) y 4 salidas distintas o más.

**Cómo mejora con el uso.**
- Lo que se guarda es el método, no la regla: "200 la hora y 3 el minuto" sale enseguida después de haber aprendido "minutos a HHMM".
- Sirve en cualquiera de las entradas y con otra cantidad de entradas.
- Los que tiene son piezas de otros: con "segundos a HHMMSS" aprendido, sale la suma de tres tiempos, que son 4 pasos.
- Guarda 12; si no entran más, olvida el que hace más que no sirve.

También: rectas de 2 y 3 entradas con multiplicadores de cualquier tamaño (`3600*a + 60*b + c`).

**Medición** (banco AP, escrito antes de implementar):
| | tk61 | tk62 |
|---|---|---|
| 25 tareas nuevas, con disco nuevo | 4 | **21**, ninguna mal |
| 12 que siguen en el mismo disco a una parecida | 0 | **9** |
| 4 que necesitan juntar lo aprendido en otras dos | 0 | **4** (sin aprender antes, 1) |
| salidas al azar, sin regla: encuentra algo con un método propio | – | **0 de 192** |

- 699 sesiones contra tk61: 536 idénticas, 156 iguales salvo un renglón de aviso (no hay regla) y 7 que ahora salen con un método propio y contestan lo mismo.
- QEMU con BIOS, 4 arranques sobre el mismo disco.

**Límites:** las clases de paso, los números comunes (2, 10, 60, 7...) y las plantillas se los dimos nosotros: el sistema los combina. No cambia su propio kernel. Una búsqueda que no encuentra nada cuesta más pasos que antes (dentro del mismo tope). tk61 no conoce los métodos propios: si se usa el disco con tk61, se pierden (las reglas no).

**Tamaño:** 15221 → 16353 palabras (quedan 31). NO probado todavía en PC real.

`./probar.sh metodo` lo muestra.

## tk61: piezas adentro de piezas, y más lugar en el código (2026-12-25)
Caso, medido antes de implementar: el sistema aprende el impuesto por tramos, y con eso aprende "lo que queda del sueldo". Con las dos ya sabidas, "lo que queda del sueldo, por b sueldos" no salía: una regla armada con otra no podía servir de pieza.

**Qué hace.** Una regla que ya usa una pieza se puede usar como pieza de una tercera, también con las entradas en otro orden:

    uso una regla que ya sabia y que usa otra (x = lo que da la cuenta de arriba):
    deducida de los datos: si a < 1000: y = a/10   (10% de a); si no: y = a/5   (20% de a)
    y con eso: y = a - x
    y con eso: y = x*b

- La tercera se guarda entera (la base, las dos cuentas y los órdenes) en unas 20 palabras.
- Valen los frenos de tk60: los ejemplos tienen que usar de verdad la base.
- La misma regla en otro orden (`y = x`) no se usa como pieza: se usa directamente su base.

**Lugar en el código.** Casi todas las rutinas terminan con las mismas 3 o 4 instrucciones. Con la directiva nueva `.salidas_cortas` del ensamblador, esas salidas son un salto a una copia única. Con la función nueva incluida, el programa baja de 15619 a 15221 palabras. Con TECLADO=0 no se usa y la imagen sigue igual a v6.2.

**Corregido:** una pieza guardada por sus módulos que no usa el primer lugar de la cadena (`a! + a`) funcionaba, pero la regla no se mostraba.

**Medición.**
- Banco AO (escrito antes de implementar), cadenas de tres reglas: 8 de 10 (tk60: 1). En una de las que faltan la primera regla se había aprendido distinta; en la otra los ejemplos no fijan el redondeo.
- Al azar: 75 de 75 cadenas bien (tk60: 34), con 2 M de pasos de media (tk60: 712 M).
- 699 sesiones contra tk60, con disco nuevo, con 4 reglas y con 10 reglas aprendidas: idénticas en los tres casos, con 0,15% más de pasos.
- QEMU con BIOS, 4 arranques.

**Límites:**
- Dos niveles: una regla con dos piezas encadenadas ya no sirve de pieza.
- Se encadena si la base es una cuenta (porcentaje, condicional o tarifa), no si se guardó por sus módulos.
- tk60 ignora las reglas de dos niveles, sin borrarlas.

**Tamaño:** 15619 → 15221 palabras (quedan 1163). NO probado todavía en PC real.

`./probar.sh cadena` lo muestra.

## tk60: lo aprendido sirve también con las entradas en otro orden (2026-12-25)
Caso, medido antes de implementar: con las horas extra aprendidas como (horas, precio), "horas extra menos 10%" con los datos como (precio, horas) no salía, ni `(c, horas, precio) menos c%`. La pieza usaba siempre las primeras entradas, en el orden en que se aprendió.

**Qué hace.** `lp_buscar` prueba cada regla larga con las entradas en todos los órdenes (2 con dos entradas, 6 con tres). Al elegir una, cambia los canales que leen sus módulos y la muestra con las letras del problema nuevo:

    uso una regla que ya sabia (x = lo que da esta):
    deducida de los datos: y = max(b*c, 3*b*c/2 - 20*c)
    y con eso: y = x - x*a/100

- La misma regla con las entradas cambiadas sale como `y = x`.
- El orden se guarda con la regla, sin ocupar más lugar.
- Las reglas que se muestran por sus módulos también se pueden reordenar, salvo las que usan bucles o piezas de la biblioteca.

**Frenos a las reglas casuales** (aparecían con la memoria llena y números chicos):
- con una pieza y menos de 8 ejemplos, no se suma nada a una fracción (`2a` salía `a - 15 + x/2`);
- una proporción sirve de pieza solo si su fracción cambia en 5 o más entre los ejemplos (`b - b*a/100` con números chicos es casi `b`);
- un condicional se reconoce de la memoria solo si los ejemplos usan sus dos partes (con `a` de 0 a 8, `y = a` se reconocía como "a menos el impuesto").

**Medición.**
- Banco AN (escrito antes de implementar): 10 de 10 (tk59: 4), y las 10 se reconocen la segunda vez.
- Al azar, con las entradas mezcladas: 38 de 40 (tk59: 20), con menos de la mitad de los pasos.
- 699 sesiones contra tk59: con disco nuevo, idénticas; con 10 reglas aprendidas, mismas respuestas, y las 2 que se muestran distinto son dos casuales que ya no salen.
- 128 sesiones con números chicos y la memoria llena: ninguna usa una pieza de más (tk59: 5).
- QEMU con BIOS, 4 arranques.

**Límites:**
- Una regla que ya tiene una pieza adentro sigue sin usarse como pieza de otra.
- Las reglas `deducida` de máximos, polinomios y tablas se usan de pieza solo en su orden.
- No conviene volver a tk59 con un disco usado en tk60: las reglas con el orden cambiado no las entiende, y alguna puede mostrarla o contestarla mal.

**Ensamblador:** ahora se detiene si dos cosas caen en la misma palabra (por ejemplo, si el autotest no entra en el sector 0).

**Tamaño:** 15383 → 15619 palabras (quedan 765). NO probado todavía en PC real.

`./probar.sh orden` lo muestra.

## tk59: la misma memoria, más reglas (2026-12-25)
Caso, medido antes de implementar: enseñando 8 reglas largas seguidas en el mismo disco, tk58 recuerda las últimas 4. Con reglas que usan una pieza, 2 de 8. Al olvidar la pieza, tampoco salen las reglas que la necesitan.

**Qué hace.** Las reglas que salen de una cuenta (porcentajes, condicionales, tarifas y las que usan una de esas como pieza) se guardan sin sus módulos. Al leerlas, los módulos se arman otra vez con la cuenta, usando las mismas rutinas que los instalaron la primera vez, y pasan por `verificar` y por todos los ejemplos, como siempre. Tampoco se guardan los ceros: una regla que ocupaba 40 a 60 palabras ocupa 6 a 16.
- Mismo lugar en el disco (127 palabras) y mismos sectores: entran unas 10 reglas.
- Las que tk53 a tk58 ya habían guardado se pasan solas a la forma compacta al arrancar, en el mismo orden.
- Si se vuelve a tk58, arranca bien y no pierde las compactas, pero no las usa.
- Las reglas que se muestran por sus módulos se guardan como antes.

**Lugar en el código.** La tabla y los módulos del autotest (225 palabras) pasan al espacio libre del sector 0, que ya se carga en memoria. Los 22 casos son los mismos.

**Medición.**
- Banco AM (escrito antes de implementar): recuerda 8 de 8 largas (tk58: 4) y 7 de 8 con piezas (tk58: 2); respuestas bien 16 de 16 (tk58: 13). La que falta se había aprendido con otra condición (`a + b < 45` en vez de `a*b < 500`) y no cumple los ejemplos nuevos.
- Los módulos armados de nuevo son iguales, palabra por palabra, a los de la primera vez, en las 16.
- 699 sesiones contra tk58: con disco nuevo, idénticas; con cuatro reglas ya aprendidas, mismas reglas y respuestas (en 337, tk58 tuvo que olvidar una regla y tk59 no).
- Con la memoria llena (10 reglas) contra un disco nuevo: las mismas respuestas en las 699.
- QEMU con BIOS, 8 arranques: aprende 6 reglas, reconoce la primera y la usa como pieza.

**Límites:**
- Se reconoce la misma regla, no una parecida que se aprendió con otro corte.
- Con más reglas guardadas hay más piezas para probar, y con pocos números distintos alguna puede acertar de casualidad: 1 de las 699 sesiones con la memoria llena (a de 0 a 6) salió con una pieza rebuscada, `a - 15 + x/2`, que cumple los ejemplos y las consultas.
- Con mucha memoria cada búsqueda prueba más piezas; si se acaba el tiempo, avisa como siempre.

**Tamaño:** 15436 → 15383 palabras (quedan 1001). NO probado todavía en PC real.

`./probar.sh muchas` lo muestra.

## tk58: lo aprendido sirve de pieza para reglas nuevas (2026-12-25)
Caso, medido antes de implementar: después de aprender las horas extra, "horas extra menos 10%" o "menos c% de aportes" no salían. Las reglas cortas aprendidas ya se usaban como pasos de otras; las largas (condicionales, porcentajes, tarifas), no.

**Qué hace.** `lp_buscar` toma cada regla larga guardada, calcula lo que da en cada ejemplo (x) y prueba con x como una entrada más: `x - x/10`, `x + 200`, `a - x`, `x*c`, `x - x*c/100`... La muestra así:

    uso una regla que ya sabia (x = lo que da esta):
    deducida de los datos: si a < 40: y = a*b; si no: y = 3*a*b/2 - 20*b
    y con eso: y = x - x*c/100

- La pieza puede tener menos entradas que el problema nuevo.
- Un condicional sirve de pieza solo si los ejemplos nuevos usan sus dos partes. Si son todos con a < 40, las horas extra son `a*b`, y la regla nueva no tiene por qué tener el corte.
- La regla nueva se guarda entera, con su pieza adentro, y la pieza usada pasa a ser la más reciente.

**Medición.**
- Banco AL (escrito antes de implementar), dos sesiones en el mismo disco: 8 de 10 (tk57: 1). Las otras 2 heredan un corte mal aprendido en la primera sesión.
- Al azar: 35 de 40 (tk57: 10), con menos de la mitad de los pasos.
- 699 sesiones contra tk57, con disco nuevo y con cuatro reglas largas aprendidas: idénticas.
- QEMU con BIOS, 3 arranques: aprende las horas extra, las usa como pieza y reconoce la regla nueva.

**Límites:**
- La pieza usa las primeras entradas, en el mismo orden en que se aprendió.
- Una regla que ya tiene una pieza adentro no se usa como pieza de otra.
- Si la pieza se aprendió con el corte mal puesto, la regla nueva lo hereda.
- La memoria larga es de 127 palabras: con reglas así entran unas 2 a 4.

**Tamaño:** 15080 → 15436 palabras (quedan 948). NO probado todavía en PC real.

## tk57: tarifas que cambian en lo que pasa de un corte, y más lugar (2026-12-25)
Caso, medido antes de implementar: horas extra ("a horas a b pesos; lo que pasa de 40, al 50% más"), "desde 10 unidades, a mitad de precio". tk56 no encontraba ninguna de las 6 del banco.

**Qué hace.**
- `si_exc`: si del lado de los números grandes no sale una cuenta común, prueba `m*a*b/d + h*b` (h de -200 a 200) y exige que las dos partes den lo mismo en algún punto del hueco. Ese punto es el corte: no hace falta preguntarlo. Ejemplo: `si a < 40: y = a*b; si no: y = 3*a*b/2 - 20*b`.
- Con 1 entrada, los condicionales se prueban antes de lo más caro: en promedio 150 millones de pasos en vez de 393. También salen por ahí los topes (`min(3*a + 2, 40)`), que ahora se pueden guardar en la memoria.
- El primer lado puede empezar con más ejemplos, y así salen porcentajes de números chicos ("si a < 50: a/4").
- Se sacó `td_rectas` (tk54), que `td_si` cubre, y `td_linea` usa el motor de los porcentajes.
- `max` y `min` de dos cuentas comparan con signo: `2ab - 20b` es negativa si a < 10 y antes se tomaba como enorme.

**Medición.**
- Banco AK (escrito antes de la parte de las tarifas): 11 de 11 (tk56: 4).
- Tarifas al azar: 38 de 40 (tk56: 0). Condicionales al azar no usados para ajustar: 56 de 60 (tk56: 49 de las mismas 60).
- 699 sesiones contra tk56: con disco nuevo cambian respuestas en 9, y en las 9 la regla nueva es más sencilla o pone el corte donde las dos partes se cruzan. Con historial no cambia ninguna.
- QEMU con BIOS: encuentra las horas extra, las guarda y en el arranque siguiente las reconoce.

**Límites:**
- La tarifa necesita 4 ejemplos o más que pasen del corte, y que corte × recargo sea entero (con corte 25 y 50% no sale: serían 12,5·b).
- Las reglas de dos rectas guardadas con tk54 a tk56 se vuelven a buscar una vez.

**Tamaño:** 15251 → 15080 palabras (quedan 1304). NO probado todavía en PC real.

## tk56: condicionales con cuentas de los dos lados (2026-12-24)
Caso, medido antes de implementar: "si a es mayor que 100, a con b% de descuento; si no, a", "si a*b llega a 500, sin envío", impuestos por tramos. De 15 reglas así, tk55 no encontraba ninguna.

**Qué hace.** `td_si` busca `si C < K: y = E1; si no: y = E2`:
- C es una entrada, `a*b`, `a + b`, o la condición `a < b`. E1 y E2 son lo que ya sabe armar tk55 (porcentajes, divisiones), más cuentas exactas y constantes.
- Ordena los ejemplos por C, estira E1 desde los más chicos todo lo que puede y con los que quedan arma E2.
- El corte es el punto donde las dos coinciden (1 entrada) o el número más redondo del hueco. Si hace falta, pide probar con un ejemplo, ahora también con 2 entradas: "Probame con 99 20".
- Si el mayor (o el menor) de E1 y E2 ya cumple todo, la regla es `max(E1, E2)` (o `min`) y no hay corte que adivinar.

También:
- Las sugerencias prueban primero "a > 100" cuando 100 ya quedó del lado de los chicos.
- Con reglas de dos rectas, porcentajes o condicionales dice `(cumple todos tus ejemplos)`. Antes decía que no había usado los 2 ejemplos reservados, y esos métodos sí los miran.

**Medición.**
- Banco AJ (escrito antes de implementar): 13 de 15 (tk55: 0).
- Condicionales al azar, con reglas que no se usaron para ajustar: 48 de 60 bien del todo (tk55: 6). En 11 no encuentra regla y en 1 le erra al corte.
- 699 sesiones contra tk55, con disco nuevo y con historial: ninguna respuesta cambia.
- QEMU con BIOS: encuentra la del descuento, asegura el corte con 3 preguntas, la guarda y en el arranque siguiente la reconoce.

**Límites:**
- Hace falta tener 3 ejemplos o más de cada lado (2 si es una constante); para porcentajes, 4 distintos o más.
- Con C = `a*b` o `a + b`, y con 3 entradas, no pide ejemplos para asegurar el corte.
- Con 1 entrada sigue tardando unos 400 millones de pasos la primera vez.

**Tamaño:** 14375 → 15251 palabras (quedan 1133). NO probado todavía en PC real.

## tk55: porcentajes y proporciones (2026-12-24)
Caso, medido antes de implementar: "a con 22% de IVA", `9a/5 + 32`, el 15% redondeado, `500 - a/3`, "a con b% de descuento" y `a*b*c/100` no salían. Otras (`15% de a`, `a*b/100`) salían, pero tarde y armadas con varios pasos.

**Qué hace.** `td_frac` busca `y = S ± (m*T + c) / d + K`, con la división que se queda con la parte entera:
- T y S son cuentas simples de las entradas: `a`, `a*b`, `a + b`, `a*b*c`...; S puede faltar. El denominador d va de 2 a 100, y también 200 y 1000.
- Cada ejemplo limita qué valores de c sirven. Si queda alguno que cumple con todos los ejemplos, hay regla. Entre las posibles elige la más sencilla.
- Con 1 entrada, si otra regla casi igual de sencilla también cumple todo, te pide probar con un número donde las dos dan distinto (hasta 4 veces).
- Si es un porcentaje, lo dice: `y = 61*a/50   (122% de a)`.
- Va después de la búsqueda común y antes de los módulos. Tras una corrección se prueba primero. Entra en el historial de métodos (12) y en la memoria de reglas largas.

**Medición.**
- Banco AI (escrito antes de implementar): 24 de 24 reglas (tk54: 15). Las 10 de control responden igual y las 4 sin regla salen idénticas.
- Reglas al azar: con 1 entrada, 118 de 120 bien del todo (tk54: 60); con 2 entradas, 40 de 40 (tk54: 24).
- 699 sesiones contra tk54 con disco nuevo: 696 idénticas; las otras 3 dan las mismas respuestas y se muestran de otra forma.
- QEMU con BIOS: encuentra `a - a*b/100`, la guarda y en el arranque siguiente la reconoce.

**Límites:**
- Con menos de 8 ejemplos solo acepta `m*T/d`, sin nada sumado.
- Con números chicos puede faltar información: el 33% de a y `(a-1)/3` dan lo mismo en muchos ejemplos.
- Con 2 o 3 entradas no pide ejemplos.

**Tamaño:** 13434 → 14375 palabras (quedan 2009). NO probado todavía en PC real.

## tk54: rectas que bajan y condicionales de dos rectas (2026-12-23)
Caso, medido antes de implementar:
- con reglas que bajan (`1000-3a`), el sistema encajaba un módulo casual: `(989*a + 8) mod 992`. Acertaba todos los ejemplos, pero con a = 0 respondía 8 en vez de 1000. Con `50000-a` no encontraba nada;
- los condicionales con el corte lejos (`si a < 40: a + 7; si no: 3*a`) no los encontraba, después de unos 400 millones de pasos.

**Qué hace.**
- `td_linea`: antes de probar módulos, mira si todos los ejemplos están en una recta que baja (o con constantes grandes). Si es así, usa esa recta.
- `td_rectas`: cuando nada más encontró una regla, prueba "si a < K, una recta; si no, otra". Pide al menos 3 ejemplos de cada lado y que acierte también los reservados. Sirve para `|a-50|`, tarifas con dos tramos, recargos.
- El corte K: si las rectas se cruzan justo en el hueco, es ese punto. Si no, propone el número más redondo y te pide probar con uno del hueco. Siguiendo las sugerencias (hasta 4) llega al corte exacto.
- Tras una corrección lo prueba primero, así que esa segunda búsqueda es inmediata. También entra en el historial de métodos (tk51) y en la memoria de reglas largas (tk53).

**Medición.**
- Banco AH (escrito antes de implementar), 1 entrada: rectas 8 de 8 (tk53: 2), dos rectas 12 de 12 (tk53: 0), cortes no redondos siguiendo las sugerencias 3 de 3 (tk53: 0). Las 7 de control y las 3 sin regla de estas familias salen idénticas.
- 699 sesiones contra tk53 con disco nuevo: 695 idénticas. Las otras 4: dos módulos casuales que ahora son la recta correcta, y dos reglas que tk53 no encontraba. Ninguna tarda más.
- Con un historial de reglas deducidas: 672 idénticas y 27 que cambian; en 11 cambia alguna respuesta, casi siempre porque tk53 ponía el corte en otro lugar del hueco.
- QEMU con BIOS: encuentra `si a < 40...`, asegura el corte con 39 y 40, la guarda y en el arranque siguiente la reconoce.

**Límites:**
- Solo 1 entrada y un solo corte.
- La primera vez igual tarda unos 400 millones de pasos, porque va al final.
- Si confirmás justo el número que te sugirió, vuelve a buscar con ese ejemplo: hay que confirmar una respuesta más para que la guarde (ya era así con las otras sugerencias).

**Tamaño:** 12844 → 13434 palabras (quedan 2950). NO probado todavía en PC real.

## tk53: recuerda también las reglas largas (2026-12-23)
Caso, medido antes de implementar: la memoria solo aceptaba reglas de 1-2 entradas y 1-2 pasos. En 341 de 699 sesiones de los bancos, una regla confirmada terminaba en `[esta regla no se guarda...]` y la vez siguiente se buscaba de cero, a veces durante 900 millones de pasos.

**Qué hace.**
- Si la regla no entra en la memoria de siempre, la guarda **tal como la encontró**: sus instrucciones y lo que hace falta para mostrarla. Sirve para polinomios, 3 entradas, tablas, módulos, máximos y mínimos, y cadenas de muchos pasos.
- Usa 128 palabras de la memoria persistente que el modo teclado no usaba. El tamaño y los sectores del disco no cambian, y los discos viejos sirven.
- Entran varias reglas largas (entre 5 y 9, según el largo), además de las 6 cortas. Si no hay lugar, olvida la que hace más que no se usa.
- Antes de correr, cada parte pasa por el verificador, y la regla tiene que cumplir todos tus ejemplos.

**Medición.**
- Banco AG (escrito antes de implementar): de 15 reglas largas, reconoce las 13 que el sistema sabe encontrar, en 0,05 millones de pasos, y las muestra igual que la primera vez (tk52: 0). `max(2a,b+5)` pasa de 920 millones de pasos a 0,06 y `4a+7b+2c+90` de 644 a 0,06.
- 699 sesiones contra tk52 con disco nuevo: solo cambian las líneas de memoria. 317 reglas que no se guardaban ahora se guardan; quedan 24 que no. Repetidas, las 444 sesiones que guardaron algo se reconocen todas y responden igual.
- Las mismas 699 con un disco cargado de reglas: 10 se reconocen de la memoria, con las mismas respuestas; el resto cambia solo en las líneas de memoria.
- Con el disco alterado a propósito (7 casos y 60 al azar) nunca respondió mal.
- QEMU con BIOS, 2 arranques: guarda `4a+7b+2c+90` y la reconoce.

**Límites:**
- No se guardan las reglas con tope o piso ni las de la cruz.
- Las reglas largas se reconocen enteras; no se usan como piezas de otras.

**Tamaño:** 12532 → 12844 palabras (quedan 3540). NO probado todavía en PC real.

## tk52: cierra rápido y puede guardar más reglas (2026-12-23)
Caso, medido antes de implementar: al cerrar una sesión con una regla deducida (`7a+3b+100`, `a mod 23`), el sistema volvía a hacer la búsqueda general para encontrar una forma corta que se pudiera guardar. Gastaba hasta 500 millones de pasos y en la mayoría de los casos no encontraba nada, porque solo probaba constantes hasta 15.

**Qué hace.**
- Si la regla es un polinomio de grado 1-2 y ya se probó que no tiene forma de 1-2 pasos, no busca más.
- Si es un módulo, un xor o una tabla que se repite, prueba directamente **todas** las formas de 1 y 2 pasos (`rc_directa`), con las constantes 0..15 y las de la propia regla. La compara con la regla en 32 puntos hasta 59999 y además tiene que cumplir todos los ejemplos y pasar por el verificador. Cuesta menos de 3 millones de pasos.
- Se quitó `tk_recadena`, que hacía la búsqueda general.

**Medición.**
- Banco AF (escrito antes de implementar), 23 reglas: guarda las 9 que tk51 no podía (`a mod 23`, `(3a) mod 17`, `a xor 200`, `(a+b) mod 19`…), no pierde ninguna de las 8 que ya guardaba, todas exactas, y no guarda ninguna de las 6 que no tienen forma corta. Una vez guardadas, la segunda sesión tarda 0,05 millones de pasos en vez de 170-360.
- `6a+11b+50` con historial: 363 → 0,56 millones de pasos en toda la sesión.
- Uno por uno contra tk51, 699 sesiones con disco nuevo: 692 idénticas y 7 donde solo cambia lo que se guarda (4 reglas nuevas y 3 en otra forma). Ninguna tarda más.
- `probar.sh`: los 11 de siempre idénticos a tk51, y el nuevo `modulo`. QEMU con BIOS, 2 arranques: guarda `a mod 23` y la reconoce.

**Límites:**
- Sigue sin guardar lo que necesita 3 pasos: `(13a+5) mod 31`, `(3a+b) mod 7`, `7a+3b+100`, la mayoría de las tablas.
- La igualdad con la regla se comprueba en 32 puntos y en los ejemplos, no con una demostración.

**Tamaño:** 12228 → 12532 palabras (quedan 3852). NO probado todavía en PC real.

## tk51: aprende qué método le sirve y lo prueba primero (2026-12-23)
Caso, medido antes de implementar con 250 sesiones de los bancos A–U: una de cada cuatro reglas (los polinomios con constantes grandes, los de 3 entradas y las tablas que se repiten) la encuentra un método "deducido" (td_per, td_dir, td_poly, td_q3). Esos métodos son baratos, pero corren recién después de que falla la búsqueda voraz, que se lleva casi todo el tiempo: por ejemplo `7a+3b+100` gastaba ~250 millones de pasos en la voraz antes de deducirla. Esas reglas no se pueden guardar en la memoria (no entran en 1-2 pasos), así que tk50 no las aceleraba.

**Qué hace.**
- Cada regla confirmada con 6 ejemplos o más anota qué método la encontró. Es un historial de las últimas 8, que se guarda en el disco (4 sectores de siempre, PERS+1016..1023, que estaba libre).
- Antes de buscar (después de la memoria), si en ese historial los métodos deducidos ganaron al menos 2 veces y más que la voraz, prueba primero td_per, td_dir, td_poly y td_q3, en ese orden. Cada uno exige lo de siempre: todos los ejemplos y los 2 reservados.
- Una regla de td_dir con módulo o con xor no se acepta en esa prueba anticipada, porque puede ser casual: con ejemplos que son todos pares de `1,5·x`, td_dir encaja `(19·a) mod 35`, mientras que la voraz da `a + a/2`. Esa regla queda para el orden de siempre, después de la voraz.
- Si uno la encuentra, lo dice: `(la encontre rapido: probe primero los metodos que mas te sirvieron ultimamente)`.
- Si ninguno, todo lo que escribieron vuelve exactamente como estaba (se guardan antes 651 palabras: la cadena y las variables de esos métodos) y la búsqueda sigue igual que en tk50.
- Con menos de 6 ejemplos no usa ni anota el historial.
- Un disco nuevo (o de tk50) no tiene historial: se busca en el orden de siempre, idéntico a tk50.

**Medición.**
- Banco AE:
  - después de 2 reglas del mismo tipo, la 3ª sale con el aviso y respuestas bien: `6a+2b+9c+40` en 0,95 millones de pasos (tk50: 667), `x³+5x²+9` en 0,58 (97) y `29x+4321` en 0,11 (128);
  - con `6a+11b+50` la búsqueda baja a 0,02 millones, pero al salir sigue la búsqueda de una forma guardable (363 en total, tk50: 617);
  - si la voraz ganó más veces, o hay menos de 6 ejemplos, o el disco es de tk50, la salida es idéntica a tk50;
  - con un historial de deducidos, 10 reglas simples dan todas bien.
- Uno por uno contra tk50:
  - con un disco nuevo, las 699 sesiones (todas las de A–U y un tercio de las demás) dan una salida idéntica a tk50;
  - con un disco cuyo historial es todo de deducidos, 799 sesiones: 508 idénticas y 291 con el aviso. En todas, las mismas respuestas que tk50. En esas 291, los pasos bajan de 40 751 a 3 724 millones (−91%).
- Antes del arreglo del módulo había **1 sesión de 799 con respuestas distintas**: la de `1,5·x` con ejemplos pares de arriba. Ahora es idéntica.
- Si ningún método deducido sirve, no queda rastro: en 1099 sesiones solo se escribe en las zonas que se reponen. Un volcado de la memoria contra tk50 en el mismo punto da diferencias solo en las variables nuevas, el reloj y la pila.
- Bancos AC y AD idénticos a tk50. `probar.sh`: los 10 de siempre idénticos, y el nuevo `metodos`.
- QEMU con BIOS, 3 arranques: el 3º sale con el aviso y responde bien.

**Límites:**
- Solo cambia el orden de los métodos deducidos frente a la voraz. Los de último recurso (dos resultados intermedios, cruz, tope) siguen al final.
- Si tus últimas reglas fueron deducidas y ahora enseñás una simple, puede encontrarla un método deducido en vez de la voraz. La regla cumple todos tus ejemplos y los reservados, pero se muestra de otra forma (`deducida de los datos: ...`) y a veces tarda un poco más (`max(a,b)`: 4,6 millones en vez de 1,1).
- Al salir, una regla deducida que no se puede guardar todavía gasta tiempo buscando una cadena equivalente (`tk_recadena`, hasta ~360 millones de pasos con `7a+3b+100`). Eso no cambió y queda para otra versión.
- Las reglas de td_dir con módulo o xor (`x mod 7`) no se aceleran.
- En 2 de esas 291 sesiones, tk51 no guarda una regla que tk50 guardaba (la deducida no tiene forma de 1-2 pasos). En otras 3 guarda una que tk50 no guardaba, y en 2 dice `[ya la recordaba]` donde tk50 la guardaba repetida.

**Tamaño:** 12047 → 12228 palabras (quedan 4156).

NO probado todavía en PC real (pruebas físicas agrupadas por hitos). Ahora el disco también se escribe al confirmar una regla con 6 ejemplos o más aunque no se guarde (para el historial): los mismos 4 sectores de siempre.

## tk50: reconoce las reglas que ya aprendió, y hay más lugar (2026-12-23)
Caso, medido antes de implementar con el banco AD nuevo (escrito y con hash antes de implementar): si le enseñabas de nuevo una regla que ya había aprendido, tk49 la buscaba desde cero. Con `3a+7` tardaba 10,9 millones de pasos y con `a·(b+2)`, 23,6 millones, aunque la tenía en la memoria. Además quedaban 1753 palabras libres (11%).

**A. Primero la memoria (`tk_memoria`).**
- Antes de buscar, si hay 6 ejemplos o más, prueba las reglas aprendidas con las mismas entradas que el problema, de la más reciente a la más vieja.
- Cada paso de la regla pasa por el verificador antes de correr, como cualquier módulo: lo que viene del disco no se ejecuta sin verificar.
- Si una cumple **todos** los ejemplos, incluidos los 2 reservados, la usa sin buscar y lo dice: `(ya la conocia: la aprendi en una sesion anterior y cumple todos tus ejemplos)`. Si la confirmás, pasa a ser la más reciente (`[ya la recordaba]`).
- Si ninguna sirve, todo queda exactamente como estaba y se busca como en tk49.
- Con menos de 6 ejemplos no prueba la memoria, por la misma razón por la que no guarda: sin ejemplos reservados una regla puede encajar de casualidad.
- Costo del intento: a lo sumo unos 28 000 pasos (6 reglas, 20 ejemplos, ninguna sirve).

**B. Más lugar.**
- En el modo teclado los textos van de a 4 letras por palabra. El ensamblador tiene una directiva nueva, `.empaquetar`, y `puts` los desarma.
- El programa baja de 14631 a 12047 palabras: quedan 4337 libres (26%).
- Lo que sale por pantalla es lo mismo, byte por byte.
- Sin la directiva el ensamblador da exactamente lo mismo que antes. Se probó con 79 kernels viejos en los tres modos, y con `eco.asm`. El ensamblador viejo no acepta `.empaquetar`: se frena con un error, no arma una imagen mala.
- `tks_g` usa `tk_escribir` (la escritura del disco estaba repetida).

**Medición.**
- Banco AD:
  - si le enseñás de nuevo una regla aprendida, con otros ejemplos, la reconoce: `3a+7` en 0,05 millones de pasos (tk49: 10,9), `a·b+5` en 0,06 (2,7) y `a·(b+2)` en 0,06 (23,6). Las respuestas son las correctas y termina con `[ya la recordaba]`;
  - con 6 aprendidas, la reconocida pasa a ser la más reciente;
  - una parecida pero distinta (`3a+8`), una que falla en un solo ejemplo y una con 4 ejemplos dan la misma salida que tk49.
- Uno por uno contra tk49, con un disco nuevo en cada sesión: las 1104 sesiones de los bancos de siempre (incluidas las 540 al azar o con empates) dan una salida **idéntica byte por byte**, y los 31 resúmenes de los bancos son iguales.
- Lo mismo con discos que ya tienen 6 aprendidas: de polinomios de 2 entradas, y de reglas no polinómicas (`x mod 7`, `x and 7`, `a and b`…). En 1004 sesiones:
  - 992 dan la misma salida y memoria que tk49, incluidas unas 570 en las que probó la memoria y ninguna servía;
  - 12 se reconocen de la memoria, con las mismas respuestas que tk49 y entre 0,06 y 0,08 millones de pasos (tk49: de 0,9 a 120);
  - en 7 de esas 12, tk49 guardaba la misma regla escrita de otra forma (`c0 AND c1` junto a `c1 AND c0`, `c1 OR c0` junto a `c0 OR c1`, o `a·(b+1)` junto a `a·b+a`) y olvidaba otra para hacerle lugar. tk50 no la repite.

  En las otras ~600 sesiones (al azar, la cruz, los topes) ninguna aprendida de esos discos cumple todos los ejemplos, así que no cambian.
- Nunca se lee un texto si no es desde `puts` (máquina instrumentada, todas las sesiones).
- Un disco con una aprendida alterada para escribir en el puerto del disco: el verificador la rechaza y no se ejecuta.
- Banco AC: igual que tk49. `probar.sh`: los 9 de siempre iguales a tk49, y el nuevo `reconoce`.
- QEMU con BIOS, 2 arranques: el primero da la misma salida que tk49 byte por byte (aprende `3a+7`). El segundo, con otros ejemplos, la reconoce y responde bien.

**Límites:**
- Solo reconoce las reglas que se pueden guardar: 1-2 entradas y 1-2 pasos. Los problemas de 3 entradas, la cruz y los topes no.
- Si dos aprendidas cumplen todos tus ejemplos, usa la más reciente.
- Cuando la reconoce no busca una segunda opinión, así que no sugiere una entrada donde otra regla daría distinto. Si la respuesta no es la que esperabas, corregila: con ese ejemplo la aprendida ya no sirve y busca como siempre.
- Una regla aprendida también se usa como pieza de otras búsquedas, como desde tk37. Eso no cambia, y a veces lleva a una regla casual: con `x mod 10` aprendida, el factorial del banco Y sale mal en tk49 y en tk50 por igual.

**Tamaño:** 14631 → 12047 palabras (quedan 4337).

NO probado todavía en PC real (pruebas físicas agrupadas por hitos). Para la PC real cambia la rutina que imprime los textos (`puts`), no el hardware; en QEMU con BIOS la salida del primer arranque es idéntica a la de tk49.

## tk49: la memoria aprende la versión corta de cada regla y, llena, olvida la menos usada (2026-12-22)
Caso, medido antes de diseñar con el banco AC nuevo (escrito y con hash antes de implementar):
- de 17 reglas simples de 1-2 entradas (`3a+7`, `a+20`, `a·b+5`, `2(a+b)`…), tk48 guardaba 4. Las demás salían con pasos de más (`×3 +3 +3 +1`), y la memoria solo acepta reglas de 1-2 pasos;
- con 6 reglas aprendidas ya no aprendía nada más.

**A. Forma mínima exacta (`rl_minima`).**
- Al salir se mira la regla confirmada. Si es un polinomio de 1-2 entradas y grado 1-2 sin la forma que acepta la memoria (o es una regla deducida de los datos), se busca la cadena más corta de 1-2 pasos que da EXACTAMENTE lo mismo, y se guarda esa.
- Cada paso suma, resta o multiplica por una entrada o por una constante de 1 a 65535 sacada de los coeficientes.
- Se comprueba que tenga el mismo grado y los mismos coeficientes. Dos polinomios de grado ≤ 2 que coinciden en 0, e_i, 2e_i y e_i+e_j son iguales siempre.
- Ejemplos: `3a+7` se guarda como `c0 MUL 3 ; c7 ADD 7`, `a+20` como `c0 ADD 20` y `a·(b+2)` como `c1 ADD 2 ; c7 MUL c0`.
- La regla con la que se trabajó no cambia: después de guardar vuelve la original. Cuesta entre 0,01 y 0,6 millones de pasos (medido); como mucho, unos 3 millones (hasta 1200 candidatos con 2 entradas).

**B. Memoria llena.**
- Las reglas aprendidas quedan en orden de uso.
- Con la memoria llena, una regla nueva entra igual y se olvida la que hacía más tiempo que no se usaba. Se muestra `[memoria llena: olvide la regla que hacia mas tiempo que no usabas]`.
- Volver a enseñar una regla que ya estaba la deja como la más reciente, y se muestra `[ya la recordaba]`.
- Las 12 reglas de fábrica no se tocan.
- El formato del disco es el mismo: sirven los discos de tk48 y tk48 lee los de tk49. Ahora el disco también se escribe al olvidar una regla y al volver a confirmar una aprendida.

**Medición.**
- Banco AC:
  - se guardan 16 de 17, todas exactas (decodificadas del disco y comparadas con aritmética de 32 bits), y la segunda vez dicen `[ya la recordaba]`;
  - `a·a+10` no se guarda: la búsqueda la armó con un paso XOR (`a² XOR 2`, que da `a²+2` porque un cuadrado nunca tiene el bit 1), y eso no se puede comprobar como polinomio;
  - de las 7 que no se tienen que guardar, no se guarda ninguna;
  - la memoria llena olvida en el orden esperado y los discos son compatibles con tk48 en los dos sentidos;
  - en la secuencia L del banco AB se guardan las 6 que se pueden (tk48 guardaba 3).
- Sin regresión, en 1102 sesiones (los bancos de siempre y 540 al azar o con empates):
  - fuera de los mensajes de memoria, la salida es idéntica a la de tk48;
  - 30 sesiones pasan de "no se guarda" a "guardado", y lo guardado da todos sus ejemplos;
  - 2029 fórmulas comprobadas, con 0 fallas.
- `probar.sh` 9/9, igual que tk48. TECLADO=0 == v6.2.
- QEMU BIOS, 2 arranques: en el primero se guarda `3a+7`; en el segundo dice "Recuerdo 1 regla(s)" y `[ya la recordaba]`.

**Límites:**
- Solo polinomios de grado 1-2 con una forma de 1-2 pasos. No se aprenden `a²+a+1`, `10a+3b` ni `50000-a`.
- Cuando una regla se usa como pieza dentro de otra, no cuenta como "uso" para la memoria.
- El mensaje "no se guarda" de siempre sigue diciendo "ya la recordaba, o no es de 1-2 entradas y 1-2 pasos", aunque ahora el primer caso tiene su propio aviso.

**Tamaño:** 14298 → 14631 palabras (quedan 1753).

NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk48: el mayor o el menor de dos cuentas, tope y piso a la vez, y aviso de memoria llena (2026-12-22)
Caso: tres cosas que tk47 no hacía (se midieron antes de diseñar, con el banco AB nuevo, escrito y con hash antes de implementar):
- el mayor o el menor de dos cuentas (`max(2a,b+5)`, `min(a+b,2c)`): 7 de 8 daban "No encontré";
- tope y piso a la vez (`min(max(a-3,0),20)`): 6 de 6 daban "No encontré";
- con 6 reglas aprendidas (la memoria llena), una regla nueva que se podía guardar decía "ya la recordaba", y no era cierto.

**A. Máximo y mínimo de dos pasos (`td_maxmin`, al final de `tk_dos`).**
- Solo en la pasada con constantes 0..15, y solo si todo lo anterior de `tk_dos` falló (después de `td_cond1`, `td_deep` y `td_cond2`).
- Se cruzan de a pares (J > I) los pasos simples de la tabla de `td_build` (entrada OP entrada o constante), con máximo y mínimo sin signo, como los selectores. Va en una rutina aparte (`td_mm`): `td_alu` y `ALUOPS` no cambian.
- Se instala `c6 = E2 ; c7 = E1 ; selector máx/mín(c7, c6)` (el de `cand_selector`). Pasa por `verificar` antes de `td_put5`, y después por `evaluar` y `validar_prueba`.
- Se muestra: `slot 2: selector: máx(c7, c6) -> c7` y `en resumen: y = max(2*a, b + 5)`.
- Cuesta 1, 5 y 12 millones de pasos con 1, 2 y 3 entradas. Hay `tk_reloj` en el lazo exterior.

**B. Tope y piso a la vez (`tt_doble`, al empezar `tk_tope`).**
- Se intenta solo si la salida mayor (hi) y la menor (lo) del entrenamiento se repiten (al menos 2 cada una) y quedan al menos 5 ejemplos en el medio, con al menos 4 salidas distintas.
- Con los del medio se busca E (la misma búsqueda interna liviana del tope, sin reservados). Se prueban, en orden, el tope solo, el piso solo y los dos. Gana el primero que acierta todo el entrenamiento y los 2 reservados. Si ninguno sirve, se sigue con el tope y el piso de tk46 como antes.
- Los dos a la vez son un solo módulo de 16 palabras (el límite del verificador): el piso con signo de tk46 y después el tope sin signo. Se muestra `slot n: tope y piso: y = min(max(y, 0), 20)`.
- Tiene los mismos guardias que el tope de tk46: 1300 millones de pasos de esa búsqueda y el corte blando. No se guarda en la memoria, igual que el tope.

**C. Resumen.**
- El corte va alrededor de la fórmula: `min(P, K)`, `max(P, K)` o `min(max(P, lo), hi)`.
- Si el último módulo es un selector igual al que arma `cand_selector` (se vuelve a armar y se comparan sus 8 palabras), se apaga mientras se sondea y se analizan sus dos canales, cada uno con su comprobación en dos puntos. Sale `en resumen: y = max(2*a, b + 5)`, y también para los selectores de antes (`y = max(a, b)`).
- Los slots del corte y del selector se vuelven a encender en todos los caminos.

**D. Memoria llena.**
- `rlib_guardar` anota cuando la regla se podía guardar pero la tabla está llena. Antes de eso mira que no estuviera repetida, así que una regla repetida sigue diciendo "ya la recordaba".
- Se muestra "[esta regla no se guarda: ya recuerdo 6 reglas aprendidas y la memoria esta llena]".
- Lo que se escribe en el disco es lo mismo que antes.

**Medición.**
- Banco AB:
  - M: 8 de 8 a 4/4, 7 de ellas con resumen. `max(2a,a+5)` sigue saliendo como condicional.
  - C: 6 de 6 a 4/4, 5 de ellas con resumen.
  - Las 4 trampas siguen sin regla, y las 4 que ya salían siguen igual.
  - 68 fórmulas comprobadas, 0 fallas.
- Prueba de memoria llena (escrita después de la línea base): las sesiones 1 a 6 se guardan; la 7 dice "la memoria esta llena"; la 8 repite una regla y dice "ya la recordaba".
- Sin regresión:
  - 1102 sesiones con tk47 y tk48 (bancos A–U, V+W, X, Y, 5, Z, AA, cruz, AB y 540 al azar o con empates).
  - 1083 son idénticas sin contar las líneas `en resumen`. Las 19 distintas son mejoras: 16 pasan de "No encontré" a una regla (entre ellas `max(2a,b+5)` en los bancos U y Z, y "tope y piso a la vez" en Z), y 3 solo ganan el resumen de un selector.
  - Ninguna regla que ya salía cambió, y no hay reglas casuales nuevas.
  - 2029 fórmulas comprobadas, 0 fallas.
- Pasos, peor caso: 1 entrada 0,68 → 0,76 mil millones; 2 entradas 1,51 → 1,49; 3 entradas 1,39 → 1,40. El mayor tramo sin chequeo sigue siendo 18 millones (`mejor_extension`).
- `probar.sh` 9/9 (`mayor` agrega `en resumen: y = max(a, b)`); TECLADO=0 == v6.2; MODO=1 intacto.
- QEMU BIOS, 2 arranques: `max(2a,b+5)` (4 4 → 9) y `min(max(a-3,0),20)` (1 → 0, 40 → 20).

**Límites:**
- `max(2a,a+5)` sale como condicional, porque `td_cond1` la encuentra antes.
- Sin resumen cuando una parte usa OR/AND entre valores no constantes. Por ejemplo, `min(max(a,5),25)` sale con `c0 OR c0` y el corte; la regla está bien.
- El máximo y el mínimo de dos cuentas son sin signo. Si una cuenta se hace negativa fuera de los ejemplos (`b - 3` con b < 3), el resultado no es el de la fórmula común. El modo teclado no usa números negativos.
- Con 2 entradas y empates en los dos extremos, si la búsqueda llega tarde al tope, el piso solo puede quedar sin probar (en su lugar se probaron los dos a la vez).
- La memoria sigue sin evicción, y `3a+7` sigue sin guardarse (candidato para tk49).

**Revisión del diseño (la otra IA), y lo que se hizo:**
- A: J > I; `tk_reloj` en el lazo exterior; 12/13 solo en `td_mm`; `verificar` antes de `td_put5`.
- B: el módulo de los dos tiene exactamente 16 palabras; hay guardias antes de la búsqueda interna; se revisaron todos los lectores de `CL_ON`; la búsqueda interna va sin reservados y cada variante se valida también con los reservados.
- C: el canal es un parámetro; los dos slots se restauran en todos los caminos; el selector se reconoce con el mismo `cand_selector`.
- D: el flag se limpia al entrar y el duplicado se mira antes.

**Tamaño:** 13629 → 14298 palabras (quedan 2086).

NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk47: la regla se muestra como fórmula, y el modo teclado no se corta por el límite de pasos (2026-12-22)
Caso: lo que se mostraba no decía qué hace la regla.
- Los condicionales y las piezas PARES salían como "pieza levantada de la biblioteca".
- Las cadenas traían pasos que se compensan: `a+b+c` aparecía como `c1 ADD c2; c7 ADD 2; c7 ADD c0; c7 SUB 3; c7 ADD 1`.
- Además, una regla confirmada seguida de correcciones sin regla posible llegaba al límite de 2000 millones de pasos de la máquina. La sesión se cortaba sin pasar por el guardado y **la regla confirmada se perdía**.

**A. Resumen polinómico.** Después de los slots se agrega `en resumen: y = ...` (también en cada parte G y H de la cruz; en H la entrada se llama b). Ejemplos: `y = a + b + c`, `y = a*a + 2*a*b + b*b`, `y = min(2*a + b, 30)`, `y = max(a - b + 2*c, 0)`.
- Primero, una interpretación abstracta del código de los módulos (sin el slot del tope) da el grado de c7 como polinomio de las entradas:
  - solo vale si no hay saltos y si LD/ST tocan únicamente canales;
  - ADD y SUB dan el máximo de los grados, MUL la suma;
  - las demás operaciones solo valen entre constantes, o con un 0 exacto (OR/XOR con 0 deja el otro valor; AND/MUL por 0 da 0).
- Si el grado es ≤ 2, o 3 con una entrada, la cadena real se corre en puntos fijos: f(0), f(e_i), f(2e_i) y f(e_i+e_j) (con grado 3 también f(3)). Los coeficientes salen de diferencias finitas exactas.
- Se comprueba en (3,5,7) y (6,2,4); si no coincide, no se muestra nada.
- No cambia la regla, ni la búsqueda, ni lo que se guarda.

**B. Condicionales legibles.** Los módulos si/entonces de `td_cond1`, `td_cond2` y `enum_cond` se muestran así:
`slot 0: si a es impar: y = a*3 + 1; si no: y = a/2`.
- Antes de imprimir se lee el módulo entero. Si algo no encaja, sigue saliendo "pieza levantada".
- Dentro de las ramas:
  - van paréntesis según la precedencia;
  - los desplazamientos se muestran como `*2^k` y `/2^k`, y AND 2^k−1 como `mod 2^k`;
  - se omiten los pasos neutros y se juntan las sumas de constantes seguidas.

**C. Corte blando del presupuesto.**
- El modo teclado deja de buscar al pasar `LIM_PASOS` (1800 millones, la misma constante que ya usaba MODO=0). La máquina sigue cortando a los 2000 millones; no se tocó la máquina ni el hardware.
- Hay chequeos de CLOCK al empezar `mejor_extension` (cubre todas las búsquedas voraces) y cada fase de `tk_buscar`, en `buscar_pares` y en los bucles exteriores de `tk_dos`. Al pasarse, cada fase termina como si no hubiera encontrado.
- Aviso de una búsqueda inicial cortada: "Se me termino el tiempo de calculo de este arranque antes de probar todo (no quiere decir que no haya regla)."
- Aviso de una corrección cortada: "...: no pude buscar con ese ejemplo (para buscar mas, volve a arrancar). Me quedo con la anterior."
- La sesión sigue, y al terminar se guarda la regla confirmada.
- El guardia del tope cuenta solo los pasos de esa búsqueda.
- Cuidados de la otra IA:
  - mientras se sondea, el slot del tope queda apagado;
  - `buscar_pares` también mira CLOCK;
  - si el corte cae en `tk_segunda`, la regla ya hallada sigue valiendo;
  - sin tiempo no se llama a `tk_recadena`.

**Medición.** Banco AA nuevo: 26 tareas y 4 escenarios, escrito y con hash antes de implementar.
- Las 26 tareas dan 4/4, con las mismas reglas que en tk46.
- Muestran fórmula 9 de 11 polinomios, 3 de 3 topes o pisos y 6 de 7 condicionales. Las que no muestran fórmula usan trucos de bits (`OR 1` sobre un número par, `(a OR 1) SHL (a AND 1)`).
- Ninguna no polinómica muestra resumen.
- La comprobación automática verificó 80 fórmulas contra las salidas impresas: 0 fallas.
- Escenarios W:
  - en tk46, W1, W2 y W3 terminaban en el límite de pasos;
  - en tk47 los tres se cortan con aviso y la sesión termina bien;
  - en W1 se guarda la regla confirmada;
  - en W2 la primera "corrección imposible" tenía regla (`si a = 6: y = 0; si no: y = a*3 + 7`) y no se reconfirmó, así que no había nada que guardar.

**Sin regresión:**
- 502 sesiones de los bancos A–U, V+W, X, Y, 5 y Z dan una salida idéntica a tk46, sin contar las líneas nuevas. En ellas aparecen 108 resúmenes y 54 condicionales legibles, y se comprobaron 1825 fórmulas sin fallas (24 de la cruz).
- 540 sesiones al azar y con empates: 535 idénticas. Las 5 distintas son búsquedas de 2 entradas con 16 a 19 ejemplos al azar que necesitan más de 1800 millones de pasos:
  - en tk46, 3 terminaban con "No encontré" y 2 llegaban al límite de la máquina;
  - en tk47 las 5 terminan con el aviso.
- El mayor tramo sin chequeo de CLOCK es de 20 millones de pasos; el margen es de 200 millones.
- Los pasos de los peores casos son idénticos (0,68 / 1,51 / 1,39 mil millones).
- `probar.sh` 9/9; TECLADO=0 == v6.2; MODO=1 intacto.
- QEMU BIOS, 3 arranques: un condicional; `min(2a+b,30)` (otra cadena con pasos de más, pero el mismo resumen); y el escenario W1 completo, que termina con "[guardado: ahora recuerdo 1 regla(s)]".

**Límites:**
- No hay resumen para OR, AND o MOD sobre valores no constantes, ni para grado 3 con más de una entrada.
- En la cruz no hay un "en resumen" de la regla entera, porque ya se muestra `y = G(a) + H(b) - c`; cada parte G y H tiene el suyo.
- Las líneas "deducida" de la parte H siguen diciendo a, como desde tk43; el encabezado aclara "su entrada es b".
- Los bucles BUCLE y las piezas MAPRED que no son polinomios siguen como "pieza levantada".
- Una búsqueda sola que en tk46 terminaba entre 1800 y 2000 millones de pasos ahora se corta.
- La cadena no se simplifica; solo se explica.

**Revisión de la otra IA**, y lo que se hizo:
- `TK_T0` no se pisa: las búsquedas internas de la cruz y del tope entran por `tkb_sub`, que no pasa por el prólogo. Se comprobó leyendo la memoria mientras corre.
- El comprobador de fórmulas ahora incluye la cruz y la aritmética de la máquina.
- Se agregó una prueba de cruz con 12 tareas: 32 comprobaciones y 0 fallas.
- `si_expr` ahora mira de forma explícita el caso de una palabra que falta.

**Tamaño:** 12022 → 13629 palabras (quedan 2755).

NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk46: topes y pisos, lineal de 3 entradas y constantes deducidas en los condicionales (2026-12-21)
Caso: reglas con un tope o un piso (`min(a+1,20)`, `min(a+b,25)`, `max(a+2c-b,0)`), lineales de 3 entradas con signo (`2a+3b-c+20`) y condicionales cuya rama es una constante mayor que 15 (`si a<5: a*a sino 40`). Antes daban "No encontré" (las causas se midieron antes de diseñar: `td_cond2` solo probaba constantes 0..15 y umbrales hasta 16, y `td_q3` no tenía la fila lineal (a, b, c)).
- **A. Fila (a, b, c) en `td_q3`** (3 palabras): `y = m0*a + m1*b + m2*c + k` con signo. Con 1 y 2 entradas la máscara ya prohíbe c, así que no cambia nada ahí. Las filas geométricas pasan a 68..82 (`Q3_NS` = 83).
- **B. Topes y pisos (`tk_tope`)**, al final de todo (después de la cruz):
  - K es la salida más grande (tope) o la más chica (piso) de los ejemplos de entrenamiento. F son los que valen K (al menos 2) y R el resto (al menos 5, con al menos 4 salidas distintas).
  - Con R se busca E en una búsqueda interna liviana: una sola pasada, sin `tk_dos`.
  - Se agrega un slot con el corte: tope `min(y, K)` (8 palabras); piso `max(y, K)` con signo, para que una E negativa dé K (11 palabras).
  - Vale solo si la regla entera acierta todo el entrenamiento y los 2 reservados.
  - Se muestra como `slot n: tope: y = min(y, 20)`.
  - No se guarda en la memoria (se guardaría E sin el corte).
  - Cuidados de la otra IA: dentro de una búsqueda interna (de la cruz o del tope) no se prueba ni cruz ni tope (`CL_SUB`); se mira que haya slot libre; MGEN y las variables vuelven ANTES de validar. CL_ON y CL_K viven en la zona que respalda `tk_ca`.
- **C. Constantes deducidas en `td_cond2`**: además de 0..15, cada salida de entrenamiento mayor que 15 se prueba como rama constante (descriptor de 16 bits).
- **Presupuesto de pasos** (encontrado al medir): la máquina corta cada arranque a los 2000 millones de pasos (el simulador y el hardware, `MAXP`). Una búsqueda fallida de 3 entradas ya usaba ~1400 millones en tk45. La primera versión del tope llegaba a 2800 millones y cortaba la sesión. Por eso la búsqueda interna es liviana y el tope no se intenta si el arranque ya usó 1300 millones de pasos (registro CLOCK).
- Medición (banco Z nuevo, 26 tareas, escrito y con hash antes de implementar):
  - 12 tareas pasan de "No encontré" a 4/4:
    - topes y pisos: `min(a+1,20)`, `min(3a+2,40)`, `min(a+b,25)`, `min(2a+b,30)`, `max(a+2c-b,0)`, `min(a+b+c,20)`, y `min(a*a,50)` (este por C);
    - lineal de 3 entradas: `2a+3b-c+20`;
    - condicionales: `si a<5: a*a sino 40`, `si a<8: 3a sino 100`, `si impar: 50 sino a`, `si a<6: a+3 sino 77`.
  - `a-b+2c+10` ya salía como cadena de 3 slots; ahora sale como `y = a - b + 2*c + 10`.
  - Siguen sin salir:
    - `max(20-2a,0)`: la búsqueda interna encuentra primero `(19*a + 20) mod 21`, que coincide con 20−2a solo hasta a = 10.
    - "tope y piso a la vez": necesitaría `td_cond2` dentro de la búsqueda liviana.
  - Las 5 trampas siguen "No encontré".
- Sin regresión:
  - 940 sesiones corridas con tk45 y con tk46: solo cambian 3, y las 3 son mejoras en A–U (`si a<6: a*a sino 36` y `min(a+1,20)` en S y U, de "No encontré" a 6/6). Todo lo demás es idéntico: V+W (116/120), X, Y, banco 5, lista geométrica y 450 sesiones al azar.
  - 90 sesiones al azar con empates en un extremo (para provocar el tope): 0 reglas casuales y 0 cortes por pasos.
  - `probar.sh` 9/9; TECLADO=0 == v6.2; MODO=1 intacto.
  - Corrección imposible con un tope instalado: se deshace. Confirmar y salir no toca el disco.
  - QEMU BIOS, dos arranques: tope con corrección deshecha; `2a+3b-c+20` (6 12 11 -> 57).
- Tiempo, peor caso (sin regla y con empates en los dos extremos, simulador): 1 entrada 1,05 -> 1,41 s; 2 entradas 2,17 -> 3,09 s; 3 entradas 2,85 -> 2,89 s (el presupuesto saltea el tope). Pasos: 0,50 -> 0,68; 1,05 -> 1,51; 1,39 -> 1,39 mil millones. Sin empates, igual que antes.
- Límites: con un solo ejemplo en el tope o el piso no se intenta (por ejemplo `suma de a y 2 por c, menos b` del banco A sigue sin salir: tiene un solo 0). Tampoco se cubren tope y piso a la vez ni `max(E1, E2)` de dos expresiones. Las reglas condicionales se siguen mostrando como "pieza levantada de la biblioteca".
- Límite anterior, que queda anotado: con 2e9 pasos por arranque, una sesión que tiene una búsqueda fallida de 3 entradas y después otra larga puede cortarse por pasos (pasaba igual en tk45).
- Tamaño: 11671 -> 12022 palabras (4362 libres).
- NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk45: el modo teclado deja de ensamblar el ciclo automático de MODO=0 (2026-12-21)
Motivo: después de tk44 quedaban 410 palabras libres, y cada método nuevo cuesta entre 150 y 500.
- **Qué cambia**: en `main`, todo el ciclo de MODO=0 (`cargar_estado`, `bucle`, `apagar`...) pasa al `.else` de `.if TECLADO`: `modo_teclado` nunca vuelve (apaga al terminar), así que con TECLADO=1 ese ciclo no se usaba. Con eso, 4168 palabras quedan inalcanzables con TECLADO=1 y se envuelven en `.ifnot TECLADO` en 16 tramos: `proponer`, `lib_elegir` .. `guardar_estado`, `evolucionar`, `imprimir_resumen`, `gen_pick`, `modulo_fresco`, `estado_inicial`, `biblioteca_guardar`, `imprimir_biblioteca`, `rl_ocupadas`, los nombres `k_0` .. `k_15` y su tabla, y textos de MODO=0. No se borra nada ni se cambia ninguna instrucción: con TECLADO=0 se ensambla exactamente lo mismo.
- **Cómo se encontró**: alcance estático desde el arranque (CALL, JMP, saltos, etiquetas en `LI`/`.word`/`.equ` y caída de un bloque al siguiente) y cobertura dinámica (un simulador que marca cada dirección ejecutada, corrido sobre todos los bancos). Quedan 13 palabras inalcanzables chicas (`w_setop`, `es_multi`) que no se tocaron.
- **Seguridad**: el ensamblador rechaza cualquier referencia desde código vivo a algo excluido (pasó con `KNOMBRES`, que nombraba `k_0`: se excluyó también). El anidamiento de los `.if` se comprobó en los 16 tramos (cuidado pedido por la otra IA).
- **Tamaño**: 15974 -> **11671 palabras (4713 libres)**.
- Medición: TECLADO=0 == v6.2 y MODO=1 == v3 (byte a byte). Con TECLADO=1, **1075 sesiones corridas con tk44 y con tk45 dan la misma salida byte a byte**: 20 bancos A–U, V+W con el arnés guiado (116/120), bancos X, Y y 5, la lista geométrica y 450 sesiones al azar. `probar.sh` 9/9 (incluye la memoria de una sesión a otra). La memoria guardada en disco es igual salvo una palabra: `MGEN+0`, la dirección del texto con el nombre de la misión, que cambia porque el código se movió y se reescribe en cada búsqueda antes de usarse. La memoria guardada por tk44 la lee tk45, y al revés (probado). QEMU BIOS con dos arranques: el primero aprende `2a+1` y la guarda; el segundo dice "Recuerdo 1 regla(s)" y resuelve `2*3^x+10`.
- Para la persona no cambia nada: mismas reglas, mismos mensajes, misma memoria.
- NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk44: potencias (r^a, r^b) como términos de td_q3 (2026-12-21)
Caso: reglas con una potencia, como `5*3^x`, `2*3^x+10`, `3^x+2x+7`, `7*2^x+50` o `3^b+a`. Antes solo salían las de base 2 que se arman con desplazamientos (`3*2^x`, `4^x`); el resto daba "No encontré". Viene del método geométrico (M2) del prototipo, pero en vez de copiarlo (que exigía x equidistantes) las potencias se agregan como términos nuevos del resolvedor `td_q3`, que despeja los multiplicadores con x cualesquiera.
- **Términos nuevos**: r^a y r^b con r = 2..6 (con r >= 7 no entran 7 ejemplos con salida <= 59999). 15 filas generadas al final de `q3_tab`: (r^a, a), (r^a, b) y (r^b, a). Forma: `y = m*r^x + n*(a o b) + c`, con m en -63..63, n despejado y c de 16 bits con signo. Con 3 entradas no se usan. Como van al final, lo que ya salía por `td_q3` sale igual.
- **Cómo se calcula**: r = 3..6 con el bucle que acepta el verificador (`LD r3, c ; LI R, |m| ; ANDI r3, 15 ; JZ r3, +3 ; MULI R, r ; ADDI r3, -1 ; JNZ r3, -3`): vale para x <= 15. r = 2 va sin bucle (`LD r3, c ; LI R, |m| ; SHL R, r3`) y vale hasta x = 31, igual que las cadenas con SHL. El módulo entero ocupa a lo sumo 14 palabras.
- **Aviso**: `tk_detecta` ahora busca el bucle (`ANDI x, 15` seguido de `JZ x`) en todo el módulo, no solo en la 3ª palabra; así, con una potencia de base 3..6 y una entrada > 15 aparece "(ojo: los bucles solo cuentan hasta 15...)". Con 2 entradas el aviso sale si CUALQUIER entrada pasa de 15 (aunque la potencia use la otra).
- **Cambio respecto del diseño aprobado**: r = 2 con SHL en vez del bucle. Motivo: en la exploración, `10*2^x` dejaba de salir por la cadena con SHL (que vale hasta 31) y pasaba al bucle (que vale hasta 15). Con SHL da lo mismo hasta 15 y sigue bien hasta 31 (medido: `10*2^20` y `10*2^25` correctos, sin aviso).
- **Cuidado de la revisión**: las máscaras de 32 bits van con `LIW` (`0xFF00FFDA` con 1 entrada, `0xFFFF001C` con 3). Además, un término geométrico no dispara el orden del par de max/min (`td_pro_ord`), que antes se activaba con cualquier término >= 6.
- **Cómo se ve**: `slot 0: deducida de los datos: y = 2*3^a + 10`; `y = 3^b + a`; `y = -2^a + 5000`.
- Medición (banco Y nuevo, 26 tareas, escrito y con hash antes de implementar): las 16 objetivo pasan de "No encontré" a 4/4 (12 de 1 entrada con r = 2..6, constante, término lineal, multiplicador negativo y x no consecutivos; 4 de 2 entradas). Las 4 que ya salían (`3*2^x`, `x!`, `x*2^x`, `b*2^a`) siguen igual, con la misma regla. Las 6 trampas (`2^x+3^x`, `100*2^x`, `7^x`, Fibonacci, azar, `3^a+3^b`) siguen "No encontré". Consultas con x > 15: base 2 bien y sin aviso; base 3 con aviso (y mal, como avisa). Lista de 14 geométricas del prototipo: de 4/14 a 14/14. Banco 5 del prototipo: de 6/7 a 7/7 (`3^b+a`, directo).
- Sin regresión: 20 bancos A–U idénticos (ninguna sesión usó una potencia; las mismas 21 sugerencias); V+W con el arnés guiado idénticos (116/120); banco X idéntico; `probar.sh` 9/9; TECLADO=0 == v6.2; MODO=1 intacto. 100 sesiones al azar de 1 entrada (x en 0..15) y 100 de 2 entradas: las mismas reglas casuales que tk43 (19 y 13, todas con salidas 0..3), ninguna con potencia; 50 "casi geométricas" (un ejemplo corrido en 1): 0 reglas. Corrección imposible con una potencia instalada: se deshace y sigue respondiendo bien. QEMU BIOS con el flujo completo (172, corrección imposible, 118108, aviso con 17).
- Tiempo: igual cuando no hay regla (0,88 / 1,96 / 2,00 s con 1, 2 y 3 entradas al azar; cruz fallida 2,26 -> 2,27 s); una potencia que sale tarda 0,17 s.
- Límites: m > 63 (`100*2^x`), dos potencias (`2^x+3^x`), r >= 7, potencia por cuadrática; con base 3..6 y x > 15 el resultado está mal (con aviso); las reglas de `td_q3` no se guardan en la memoria.
- Tamaño: 15831 -> 15974 palabras (410 libres).
- NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk43: datos en cruz para 2 entradas (G(a) + H(b) o G(a) · H(b)) (2026-12-20)
Caso: funciones de 2 entradas que se separan en una parte de a y otra de b, como `per3(a) + b²` o `(a+1)·(b²+1)`. La búsqueda de 2 entradas no las encontraba ("No encontré"), aunque cada parte por separado sí sale con los métodos de 1 entrada. Viene de la fase 2C del prototipo (`metodos/`); se adoptó la forma que propuso la otra IA: correr G y H por separado en cada consulta, sin fundirlas en módulos.
- **Cuándo**: solo con 2 entradas y solo cuando TODA la búsqueda normal falló (después de la pasada con constantes 0..15). Por construcción, nada de lo que hoy sale cambia.
- **Qué datos hacen falta (la "cruz")**: a0 = la a más repetida y b0 = la b más repetida; al menos 5 ejemplos con b = b0 (línea A), al menos 5 con a = a0 (línea B) y **al menos 3 sueltos** (a distinta de a0 y b distinta de b0). Los sueltos no se usan para buscar: solo comprueban.
- **Cómo**: con la línea A se arma una misión de 1 entrada (x = a) y se busca G con el mismo ciclo de siempre; con la línea B, H (x = b). Después c = G(a0), que tiene que coincidir con H(b0). Se prueba `y = G(a) + H(b) - c` y, si no, `y = G(a) · H(b) / c` (c != 0, división exacta). Se acepta solo si acierta TODOS los ejemplos.
- **Cuidados pedidos por la otra IA**: antes de buscar G y antes de buscar H se reinician TK_KM, TK_HINT, PER_SUG y DR_SHOW, y SG_NH = 2 mientras tanto (sin segunda opinión ni sugerencias adentro); al terminar todo vuelve como estaba (ejemplos, entradas, SG_NH) y TK_HINT = 0. Al salir, si la regla es una cruz no se llama a `tk_recadena` ni a `rlib_guardar` (mensaje "esta regla no se guarda"). Todo vive en 0xED00..0xF08C (memoria libre): CZ_G y CZ_H (189 palabras cada una: bloque de P_EST + variables con que se muestra), copia de MGEN y copia de toda la zona para deshacer una corrección.
- **Cómo se ve**:
```
Encontre una regla:
   y = G(a) + H(b) - 8
   G(a): y con b = 2:
   slot 0: deducida de los datos: y = tabla que se repite cada 3: 8, 4, 11 (segun a mod 3)
   H(b): y con a = 3 (su entrada es b):
   slot 0: c0 MUL c0 -> c7
   slot 1: c7 ADD 3 -> c7
   slot 2: c7 ADD 1 -> c7
(ademas acerto 4 ejemplos sueltos, que no use para buscarla)
```
  (en H, la entrada que aparece como `a` o `c0` es b). Con la cruz no se muestra la nota de los 2 ejemplos reservados: la cruz usa todos los ejemplos, y en su lugar dice cuántos sueltos acierta.
- **Cambio respecto del diseño aprobado**: se pedían >= 2 sueltos; con salidas 0/1 al azar en forma de cruz eso dejaba pasar 10 reglas casuales de 100 (8 de ellas con exactamente 2 sueltos). Con >= 3: 4 de 100 en semillas nuevas. Las tareas del banco no cambian (todas traen 4 sueltos).
- Medición (banco X nuevo, 12 tareas, escrito y con hash antes de implementar): las 4 tareas objetivo pasan de "No encontré" a 4/4: `per3(a)+b²` (suma), `(a+1)·(b²+1)` (producto), `per4(a)+3b` (suma, con el punto de cruce), `per3(a)·(b+2)` (producto). No separable (`per3(a)·b + a²`), casi cruz (líneas de 4) y azar: siguen "No encontré". Las 5 que ya salían, iguales. Banco 5 del prototipo (disposición en cruz): de 4/7 a 6/7 (`3^b + a` sigue sin salir: H necesita 3^b y el método geométrico no está en el kernel).
- Sin regresión: 20 bancos A–U idénticos (la cruz no se activó nunca, mismas 21 sugerencias); bancos V+W con el arnés de la sugerencia: idénticos (116/120); `probar.sh` 9/9; TECLADO=0 == v6.2; MODO=1 intacto; 100 sesiones de 2 entradas al azar: mismas reglas casuales. Confirmar una cruz y salir deja el disco idéntico byte a byte (la memoria de reglas no cambia; la sesión siguiente recuerda lo mismo). Corrección imposible con la cruz instalada: se deshace y la cruz sigue respondiendo bien. QEMU BIOS con el flujo completo (20, corrección imposible, 144).
- Tiempo: igual cuando no hay cruz; con datos en cruz se suman las dos búsquedas de 1 entrada: peor caso medido +0,7 s en el simulador (G sale y H no).
- Límites: la cruz no se guarda en la memoria de reglas; hay que dar los ejemplos en cruz (no hay una pregunta que los pida); con salidas 0/1 puede salir una regla casual (4 de 100 al azar; las reglas casuales con 0/1 ya existían por la búsqueda normal: 24 de esas 100); con la cruz no se muestra el aviso de bucles; con c = 0 se ve `- 0`.
- Tamaño: 15322 -> 15831 palabras (553 libres).
- NO probado todavía en PC real (pruebas físicas agrupadas por hitos).

## tk42: período con una clase faltante -> pregunta activa (2026-12-20)
Caso: los ejemplos de una tabla periódica no traen ninguna entrada de una clase (por ejemplo, ningún a con a mod 3 = 2). tk41 no instala la tabla (no inventa) y td_dir instala una regla como `(8a + 6) mod 12`, que cumple los ejemplos pero falla en esa clase. Ahora el sistema pide un ejemplo de la clase que falta.
- **Detección** (en td_per, con los ejemplos de entrenamiento): falta exactamente 1 clase, ninguna clase tiene un solo ejemplo, k >= 3, las clases presentes son consistentes y no constantes. Se sugiere X = la menor entrada >= la menor de los ejemplos que cae en la clase que falta (<= 59999). Restricción a 1 clase faltante pedida por la otra IA: con 2, al responder las dos preguntas quedarían 2 clases de un ejemplo y la tabla igual no se instalaría.
- **Instalación**: td_per acepta ahora a lo sumo una clase con un solo ejemplo (las demás >= 2, y al menos 2 clases con >= 2). Así el ejemplo que aporta la persona completa la tabla; sin esto, `tk_ca` habría descartado el ejemplo correcto (vuelta atrás) y repetido la pregunta.
- **Dónde vive la sugerencia**: PER_SUG (0xECE5), puesta a 0 al empezar cada búsqueda; al final (`tkb_f`) se copia a TK_HINT solo si la búsqueda tuvo éxito, PER_SUG != 0 (pedido de la otra IA), no hay otra sugerencia (la de tk_segunda compara dos reglas concretas y tiene prioridad), la regla no es la tabla y quedan sugerencias en la sesión (tope de 2, compartido con tk_segunda). Se muestra con el mensaje de tk31: "(ojo: con estos ejemplos tengo mas de una regla posible. Probame con X ...)".
- **Flujo**: "per3 sin resto 2" -> regla mod 12 + "Probame con 2" -> el sistema dice 10 -> la persona corrige 9 -> nueva búsqueda -> "tabla que se repite cada 3: 6, 2, 9" -> 5 -> 9. Si la regla anterior acertaba (a mod 5 sin el resto 4: sugiere 4, da 4), con Enter el resultado pasa a ser ejemplo y se instala una tabla equivalente.
- Medición: arnés que responde la sugerencia con el valor verdadero sobre los bancos V y W: 107 -> 116 respuestas correctas de 120 ("per3 sin resto 2" 3/6 -> 6/6 y 2/4 -> 4/4; "per8 rango 15" 0/4 -> 4/4 por la instalación con una clase de un ejemplo). 20 bancos A–U con respuestas idénticas y exactamente las mismas 21 sugerencias que tk41 (ninguna nueva). 100 sesiones al azar con salidas chicas y 60 adversas (una clase de un ejemplo, salidas 0..1): mismas reglas casuales y sugerencias que tk41, ninguna por tabla. Memoria (a mod 5 -> suma(i mod 5), max(a mod 5, b mod 5)) intacta. probar.sh 9/9; TECLADO=0 == v6.2; MODO=1; tiempos iguales; QEMU BIOS con el flujo completo.
- Costo declarado: con la instalación relajada, algunas funciones periódicas que antes se mostraban como fórmula (2a mod 5 + 1, a² mod 7, a mod 5 con 13–16 ejemplos) ahora se muestran como tabla; las predicciones son las mismas y en la memoria se guardan como cadena (tk_recadena).
- Tamaño: 15258 -> 15322 palabras (1062 libres).
- NO probado todavía en PC real (pruebas físicas agrupadas por hitos, acordado).

## tk41: método del período (tabla que se repite cada k), traído del prototipo de generación de métodos (2026-12-19)
Primer método descubierto por el prototipo (M1 de `metodos/`: "buscar el período y repetir la tabla") que pasa al kernel. Antes, un período arbitrario como 6, 2, 9 no se podía expresar: td_dir inventaba reglas como `(8a + 6) mod 12` (cumplen los ejemplos, fallan en otros) o no encontraba nada.
- Antes se probó un aviso de "consulta en un resto sin ejemplos" y se descartó por las mediciones: 2 avisos verdaderos, 23 falsos y el único error real sin detectar (ver `claude/plan_tk41_aviso_residuos.md`).
- **`td_per`** (1 entrada, al comienzo de `tkb_r`, antes de td_dir): para k = 2..8 con 2k <= ejemplos de entrenamiento, exige que estén todas las clases a mod k, cada una con >= 2 ejemplos y la misma salida, y que no sea constante; toma el k más chico. Si falta alguna clase, no se instala (no inventa).
- **Sin tablas en memoria** (el verificador no permite leer memoria indexada) ni escalera de saltos (no cabría con k >= 5): la tabla va empaquetada en una constante. Módulo de <= 12 palabras: `LD r2,c0; MODI r2,k; MULI r2,b; LI r1,C (+SHLI/ORI); SHR r1,r2; ANDI r1,2^b-1; ADDI r1,m (o LI r3,m; ADD si m > 32767); ST; RET`. Cubre k = 8 con valores que varían hasta 15, k = 4 hasta 255, k = 3 hasta 1023, k = 2 hasta 65535.
- Se muestra `y = tabla que se repite cada k: T0, T1, ... (segun a mod k)`. Los datos de la tabla viven en las variables de td_q2 (eliminado en tk40), que ya estaban en el respaldo del rollback.
- Ajustes pedidos por la otra IA en la revisión del diseño: `tk_recadena` también corre después de td_per (así `a mod 5` capturado como tabla se sigue guardando en la memoria: comprobado, después de guardarlo salen `suma(i mod 5)` y `max(a mod 5, b mod 5)` desde la biblioteca); rollback de la tabla; base > 32767.
- Medición: banco W nuevo (15 tareas, escrito antes): 7 periódicas pasan de "No encontré" a 4/4 (k = 3..7, valores grandes, base 5000); `per2` ahora sale como tabla; `per8 rango 15` no sale (con 18 ejemplos, los 2 reservados son de la misma clase y queda 1 ejemplo de entrenamiento en ella: hacen falta ~20 ejemplos bien repartidos para período 8); `per3` sin una clase sigue igual que antes (no se instala, por diseño). Banco V: 51 -> 57 respuestas correctas de 60.
- Sin regresión: 20 bancos A–U idénticos a tk40; `probar.sh` 9/9; TECLADO=0 == v6.2; MODO=1 intacto; 100 sesiones al azar con salidas chicas (0..1 a 0..15): 11 reglas casuales en tk40 y las mismas 11 en tk41, ninguna por tabla; mismos tiempos; rollback probado; QEMU BIOS (6, 2, 9 -> 14 -> 9).
- Límites: solo 1 entrada; si falta una clase, no ayuda (td_dir puede seguir inventando un módulo grande: pendiente usar la pregunta activa de tk31 para pedir un ejemplo de la clase que falta); la tabla no se guarda en la memoria si no hay una cadena equivalente.
- Tamaño: 14967 -> 15258 palabras (1126 libres).
- NO probado todavía en PC real.

## tk40: se elimina `td_q2` (queda cubierto por `td_q3`) (2026-12-18)
Limpieza de código propuesta por la otra IA. Las 9 parejas de términos de `td_q2` (tk35: `m1*T_i + m2*T_j + c` con m en 0..63) ya están en `q3_tab` (tk36), con multiplicadores con signo y rango mayor. Se quitaron `td_q2`, `td_inst_q2`, `dr_q2` y `dq_tab`; `dq_tv`, `dq_emt` y `dq_pm` se conservan porque los usa `td_q3`. Sin cambio de comportamiento buscado.
- Verificación antes de borrar (variante que solo saltaba la llamada) y después: los 20 bancos A–U con resultados idénticos a tk39 tarea por tarea; barrido de lo que cubría `td_q2` (9 parejas x m1 en 1,7,63 x m2 en 2,30,63 x c en 0,40,500 = 243 casos): 243/243 en tk39 y en tk40; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 intacto; 90 sesiones al azar sin reglas espurias; mismos tiempos (sin solución 0,92/1,67/2,54 s; `5a²+3b+40` 0,40 s); QEMU BIOS `5a²+3b+40` -> 3 4 -> 97. Única diferencia visible: en alguna regla el orden de los términos al mostrarla (`63*a*b + 63*b*b` en vez de `63*b*b + 63*a*b`).
- Tamaño: 15192 -> 14967 palabras (se liberan 225; quedan 1417 libres). La estimación previa de 350–400 no contaba que `dq_tv`, `dq_emt` y `dq_pm` siguen en uso.
- NO probado todavía en PC real (no cambia nada que se pueda observar; se probará con la próxima tanda).

## tk39: selectores mezclados con entradas sueltas, y max/min de piezas aprendidas (2026-12-18)
Origen: banco U medido sobre tk38 antes de tocar código, en dos familias separadas (`claude/medicion_banco_U_tk38.md`): (a) selector + entrada suelta con 3 entradas: 3/14; (b) `max/min(p(a), p(b))` con una pieza aprendida: 0/10 (incluso con la pieza guardada).
- **(a) `td_q3` con 3 entradas**: términos nuevos 9 = `c`, 10..15 = max/min de los pares (a,b), (a,c), (b,c); con 3 entradas se habilitan también `a` y `b` sueltos. 39 filas nuevas (parejas) al final de `q3_tab`: max3/min3 con una entrada, cada selector de par con una entrada, y dos selectores de pares. Máscaras de términos por cantidad de entradas: 1 -> 65498, 2 -> 65280, 3 -> 28. Los selectores usados se instalan empaquetados desde el slot 0 (c5, luego c6; `td_sel3`, cada módulo pasa por `verificar`), con un mapa (`Q3_SC5`, `Q3_SC6`) que dice qué término quedó en cada canal; la combinación va al slot siguiente (`Q3_NSL`), así el slot 0 nunca queda vacío. Selector de par: módulo de 8 palabras; max3/min3: tablas fijas de 13 palabras con el canal destino parcheado.
- **(b) `enum_mapred`**: combinadores fijos `max` (RV_O = RL_N) y `min` (RL_N+1), que no ocupan lugar en `P_RLIB`; se emiten en línea (`emit_mm`, 4 palabras) y se prueba una sola orientación. Módulo de 10 palabras con 2 entradas y pieza de 1 slot; con 3 entradas 16. `imprimir_modulo` distinguía el bucle viejo de 10 palabras solo por la tercera instrucción: ahora además exige un `JNZ` (si no, se imprime como pieza levantada). Todo bajo `.if TECLADO`.
- Medición: banco U (a) 3/14 -> **12/14** (fallan `min(a+1,20)` y `max(2a,b+5)`: selector sobre expresiones, otra familia); (b) `max/min(p(a),p(b))` con 5 piezas: 0/10 -> **10/10 tras la sesión que enseña p** (en frío siguen sin salir, como debe ser); `p(a)+p(b)` y `p(a)*p(b)` siguen saliendo. Banco S 18/20 -> 19/20; banco T 17/18 -> 18/18.
- Barrido de signos de los términos nuevos con 3 entradas (8 parejas de términos x signos x constantes, incluye todo negativo con `c >= 0` y 0/1/2 selectores): 263 casos, 0 fallos con semillas fijas. Con otras semillas aparecieron reglas distintas pero equivalentes en los 12 ejemplos (por ejemplo `max(a,b,c) - b + 300` en vez de `max(a,c) - min(b,c) + 300`, que coinciden en los 12 datos): es ambigüedad de los datos, no un error; con 3 entradas conviene dar ejemplos variados.
- Sin regresión: 17 bancos A–R idénticos a tk38 tarea por tarea; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 90 sesiones al azar sin reglas espurias, y 40 más con 3 piezas en la biblioteca y salidas 0..15: 0 espurias; tiempos del peor caso iguales (0,93/1,67/2,56 s).
- QEMU BIOS, dos arranques en el mismo disco: arranque 1 enseña `a mod 7` (guardada); arranque 2 `max(p(a),p(b))` -> `pieza levantada ... 10 palabras`, 13 6 -> 6 (sin la memoria da "No encontré").
- Tamaño: 15192 palabras (1192 libres antes de VARS = 0x4000).
- Límites: con 3 entradas a lo sumo 2 selectores por regla; sin selectores sobre expresiones (`min(a+1,20)`); `max/min` de piezas solo con una pieza unaria guardada (en frío solo la identidad, que ya cubrían los selectores).
- Probado en PC real (2026-12-18 ~21:00, 3 de 3, reservados acertados): arranque 1 `a mod 7` (10 ejemplos) -> `y = (a) mod 7`, 13 -> 6, guardada; arranque 2 `max(a mod 7, b mod 7)` (10 ejemplos) -> `Recuerdo 1 regla(s)`, `pieza levantada de la biblioteca ... 10 palabras`, 13 6 -> 6; arranque 3 `max(a,b)+2c` (10 ejemplos) -> `y = max(a,b) + 2*c`, 4 20 8 -> 36.
- Corrección de documentación: el párrafo de auditoría de tk36 (caso de 17 palabras) había quedado copiado por error en las secciones tk27–tk35; ahora está solo en tk36.

## tk38: máximo, mínimo y suma como términos (selector + aritmética) (2026-12-18)
Origen: banco S (20 tareas de la familia "selector + aritmética") sobre tk37: 9/20. Fallaban `max*2+min`, `max+2*min`, `2*max-min`, `min*2+5` (2 entradas) y todo lo de 3 entradas (`mediana de 3`, `max-min de 3`, `max+min de 3`, `suma de los 2 mayores`). Causa: la búsqueda voraz solo mide `c7` y los selectores existentes admiten un solo paso aritmético después; una combinación lineal de `max` y `min` no era alcanzable.
- **`td_q3` con tres términos nuevos**: `6 = max`, `7 = min` (de a, b; con 3 entradas de a, b, c) y `8 = suma a+b+c` (solo 3 entradas). Se agregaron 8 filas a `q3_tab` (al final, para no alterar el orden de las anteriores): `(min, max)`, `(max, a)`, `(max, b)`, `(min, a)`, `(min, b)` para 2 entradas; `(min, suma)`, `(max, suma)` y la terna `(min, max, suma)` para 3 entradas. Con 3 entradas solo valen filas con términos 5..8; las ternas piden >= 6 ejemplos de entrenamiento. `dq_tv3` calcula los términos (con 3 entradas lee c con `td_ex`).
- **Emisión con 2 entradas**: 8 palabras ordenan el par (`r5 = max`, `r6 = min`, `td_pro_ord`) y luego cada término es `MOV` + `MULI`; cabe en 16 palabras (peor caso 16).
- **Emisión con 3 entradas**: tres slots. Slot 0 = máximo de c0..c2 -> c5, slot 1 = mínimo -> c6 (tablas fijas de 13 palabras, `t3_max`/`t3_min`, copiadas con `td_pro3`); slot 2 = combinación `m0*c6 + m1*c5 + m2*(c0+c1+c2) + c` (peor caso 15-16 palabras). La mediana sale como `y = -min(a,b,c) - max(a,b,c) + (a+b+c)`. `imprimir_modulo` imprime la regla deducida solo en el slot 0 (antes de este cambio habría salido tres veces).
- Medición (bancos escritos antes de medir): banco S (20 tareas): tk37 9/20 -> **tk38 18/20**. Banco T (18 tareas nuevas, no usadas para desarrollar): tk37 4/18 -> **tk38 17/18** (todas 6/6). Fallan solo `max(a,b)+2c` y `max(a,b,c) + c` (mezclan un selector con una entrada suelta de otro tipo) y `min(a+1,20)`.
- Sin regresión: los 17 bancos A–R sobre la imagen final: 7 tareas pasan de "no encontró" a regla 6/6 (`rango de 3`, `max+2*min`, `max-min de 3`, `mediana de 3`, `max+2min`, `max*2+min`, `rango de 3 (max-min)`) y 0 empeoran; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 90 salidas al azar (1/2/3 entradas) sin reglas espurias; peor caso sin solución sin diferencia de tiempo (0,92/1,74/2,56 s -> 0,93/1,73/2,54 s con 1/2/3 entradas).
- QEMU BIOS: mediana de 3 con 9 ejemplos (4 20 8 -> 8) y los dos arranques de tk37 (`a xor 5` guardada; suma de `(i xor 5)` desde la biblioteca, 10 -> 63) siguen igual.
- Ejemplos mínimos medidos (8 semillas por caso): mediana de 3 necesita 8 (6 de entrenamiento) ; `max*2+min` necesita 7. El README general sigue recomendando ~12 variados.
- Límites: solo combinaciones lineales de `max`, `min` (y la suma con 3 entradas) con multiplicadores enteros (±63 en parejas, ±31 en ternas) y una constante; sin `div` (el promedio de los extremos sale por otra vía); no se guarda en la memoria (3 slots; con 2 entradas la regla no es de 5 palabras); con 3 entradas no hay términos sueltos `a`, `b`, `c`.
- Auditoría de la otra IA: encontró un bug real en `i3_c` (`JZ r1, di_f` en vez de `JZ r1, i3_f`): con 3 entradas, todos los multiplicadores negativos y `c >= 0` (`500 - max(a,b,c)`, `500 - max - min`) la combinación pisaba el slot 0 y la regla no se instalaba. Corregido. También señaló que con 2 entradas y todo negativo (`500 - 2*max - 3*min`) el módulo llegaba a 17 palabras: ahora los términos max/min usan directamente r5/r6 (sin `MOV`), máximo 15. Y `td_pro3` ahora pasa los dos módulos fijos por `verificar`. Barrido de signos (106 combinaciones `m0*min + m1*max + c` con 2 y 3 entradas): antes de la corrección fallaban 13, ahora 0. Se repitió toda la regresión (17 bancos: 7 mejoras, 0 empeoran; S 18/20; T 17/18; probar.sh 9/9; invariantes; 90 al azar sin espurias; tiempos iguales; QEMU `500 - max3 - min3`, 4 20 8 -> 476).
- Probado en PC real (2026-12-18 ~17:40, 3 de 3, reservados acertados): mediana de 3 (10 ejemplos) -> `y = -min(a,b,c) - max(a,b,c) + (a+b+c)`, 4 20 8 -> 8; `max*2+min` (9 ejemplos) -> 9 14 -> 37; `2*max-min` (8 ejemplos) -> 9 14 -> 19. Además, dos ejemplos mal tecleados (`211` y `6 10` con 2 entradas) se rechazaron y se volvieron a pedir.

## tk37: lo aprendido en una sesión se usa dentro de un bucle en la siguiente (2026-12-18)
Origen: un diagnóstico de 18 pares de sesiones (`claude/diagnostico_persistencia_tk36.md`) mostró que la persistencia no cambiaba ningún resultado. Causas: (1) `cand_bucle` usaba la pieza guardada solo como **filtro** de `i` y acumulaba siempre `i`, nunca `p(i)`; (2) desde tk30 las reglas `a mod k` y `a xor k` las deduce `td_dir` y ya no se guardaban (en tk29 sí).
- **Modo mapeo en `cand_bucle`** (solo `.if TECLADO`; `RV_PP = 2`): no filtra y acumula `p(i)` (la salida de la pieza en r4): `acc = op2(acc, p(i))` para `i = x..1`. `enum_bucle` prueba ahora tres modos (filtro positivo, negativo, mapeo). +7 palabras.
- **`tk_recadena`**: al guardar una regla confirmada que dedujo `td_dir`, se busca en silencio la cadena equivalente (constantes 0..15) para que `rlib_guardar` pueda recordarla; si no hay cadena no se guarda nada (`7a+340` no se guarda, sigue sin caber). +36 palabras (incluye un `CALL podar` tras validar, como en `tk_buscar`, sugerido por la auditoría).
- Medición (pares de sesiones, sesión 2 = `suma de p(i)` para `i = 1..a`, 4 entradas nuevas): para `a mod 5`, `a mod 7`, `a xor 9`, `a xor 5`, `a xor 3` tk36 da NO en frío y NO tras la sesión 1; tk37 da NO en frío (no inventa nada) y **4/4 tras la sesión 1**. Primera mejora medible por aprendizaje entre sesiones.
- Sin regresión: bancos A–R (17 bancos) con resultados idénticos a tk36 tarea por tarea; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 45 salidas al azar con la biblioteca poblada: ninguna regla espuria; sin solución con la biblioteca llena: 1 entrada 0,97 -> 1,13 s, 2 entradas 1,87 -> 1,89 s; cierre de una sesión con regla de `td_dir`: 0,17 -> 0,52 s.
- QEMU BIOS con **dos arranques seguidos en el mismo disco**: arranque 1 enseña `a xor 5` (`[guardado: ahora recuerdo 1 regla(s)]`); arranque 2 dice `Recuerdo 1 regla(s)`, arma `suma de (i xor 5)` desde la biblioteca (12 palabras) y `10 -> 63`, correcto. Imagen: 14459 palabras (límite 16384).
- Auditoría: aprobada por la otra IA (nota menor aplicada: `podar` en `tk_recadena`; se repitió toda la regresión con resultados idénticos).
- Límites: solo suma/combinadores de 1 slot de la biblioteca (ADD, SUB, MUL, SLT, SEQ); no entra `max(p(a),p(b))` (selector); la pieza debe ser de 1–2 slots de 5 palabras; el bucle recorre `i = x..1`.
- Probado en PC real (2026-12-18 ~16:35), dos arranques seguidos en el mismo pendrive: arranque 1 enseña `a xor 5` (9 ejemplos; `[guardado: ahora recuerdo 1 regla(s)]`, 4 -> 1); arranque 2 dice `Recuerdo 1 regla(s) aprendida(s)`, arma `suma de (i xor 5)` con `pieza levantada de la biblioteca ... 12 palabras` y 10 -> 63 (los 2 ejemplos reservados pasaron en ambos).

## tk36: multiplicadores con signo y hasta 3 términos (2026-12-18)
Nueva etapa `td_q3` (1 o 2 entradas), después de `td_q2` y antes de `tk_dos`. Modelo `y = m0*A + m1*B + m2*C + c`, con términos `a`, `b`, `a*a`, `b*b`, `a*b`. Se recorren las 10 parejas y las 10 ternas posibles; `m0` y `m1` se recorren **con signo** (parejas: m0 en −63..63; ternas: ambos en −31..31) y el último multiplicador `m2` se **despeja** por división exacta con signo (como en tk34): `m2 = (dY − m0·dA − m1·dB) / dC`, en −4096..4095. La constante sale del primer ejemplo (16 bits con signo) y se comprueban todos los ejemplos. Las ternas piden ≥ 6 ejemplos de entrenamiento (≥ 8 en total). Con 1 entrada solo entra la pareja (`a*a`, `a`): sirve para `500 − a*a`, que `td_poly` no cubre por tener coeficiente principal negativo.
- Emisión: restas con `SUB`; primero los términos positivos y luego los negativos (si todos son negativos se parte de `LI r1, c`), así una terna densa cabe en 16 palabras. Se muestra como `y = -a*a - b + 300`.
- Medición (bancos escritos antes de medir): banco P (12 tareas con negativos y 3 términos): tk35 5/12 -> **tk36 12/12**; banco Q (12 tareas nuevas, no usadas para ajustar): tk35 3/12 -> **tk36 12/12**; banco N: 11/12 -> 12/12 (`b²−3a+200`).
- Sin regresión: bancos A–M con resultados idénticos a tk35 tarea por tarea; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 60 salidas al azar con 1/2/3 entradas: ninguna regla espuria; tareas no polinómicas (max, min, xor, and, a>b, ...) sin cambio; sin solución: +0,01 a +0,03 s; QEMU BIOS OK (`500 − a²`, 10 -> 400). Imagen: 14416 palabras (límite 16384).
- Bug encontrado y corregido durante las pruebas: (1) un bucle con `SLTI` sobre el mismo registro del índice colgaba la búsqueda con 1 entrada; (2) el rollback de `tk_ca` copiaba 7 palabras desde `Q3_T0` en vez de `Q3_M0` y, tras rechazar un ejemplo inconsistente, la regla vieja se mostraba con coeficientes equivocados (la regla instalada era correcta).
- Límites: con entradas grandes (a*a > 2^31) el despeje puede fallar y se pierde la regla (nunca se acepta una regla falsa: todo se comprueba al final); sin módulo; sin 4 o más términos. Siguen sin resolverse `max-min de 3`, `mediana de 3`, `max + 2*min`.
- Auditoría: aprobada por la otra IA, que señaló un caso de 17 palabras (terna densa con el primer término negativo). Se comprobó que es real y más común de lo que parecía (`700 − 2ab + 3b² + 4a²` no se instalaba). Arreglo: se emiten primero los términos positivos y, si todos son negativos, se parte de `LI r1, c`. Con eso el peor caso es 15–16 palabras; se repitió toda la regresión (resultados idénticos).
- Probado en PC real (2026-12-18 14:34, 3 de 3): `5a²+3b+40` (7 ejemplos) -> `y = 5*a*a + 3*b + 40`, 3 4 -> 97; `a*b+200` (8 ejemplos) -> `y = a*b + 200`, 6 5 -> 230; `500-a²` (9 ejemplos, 1 entrada) -> `y = -a*a + 500`, 10 -> 400.

## tk35: polinomios de dos entradas con hasta 2 términos (2026-12-18)
Nueva etapa `td_q2` (2 entradas), después de `td_poly` y antes de `tk_dos`. Modelo: `y = m1*T_i + m2*T_j + c` con términos `a`, `b`, `a*a`, `b*b`, `a*b`; multiplicadores 0..63; la constante `c` se **deduce** del primer ejemplo (debe caber en 16 bits con signo). Se recorren las 9 parejas de términos salvo (a, b), que ya cubre `td_dir`. Un solo término es el caso `m2 = 0`. Se exigen ≥ 5 ejemplos de entrenamiento; el resto y los reservados lo comprueban. Se emite sin bucles (≤ 12 palabras) y se muestra como `y = 5*a*a + 3*b + 40`.
- Cuidado de la otra IA incorporado: nada de barrido denso sobre 5 coeficientes; a lo sumo 2 términos activos (9 parejas x 64 x 64 comprobaciones, la mayoría sale en el primer ejemplo).
- Medición (bancos escritos antes de medir): banco M (8 tareas con constantes grandes o 3 entradas): tk34 5/8 -> **tk35 7/8**; banco N (12 polinomios 2D nuevos, no usados para ajustar): tk34 5/12 -> **tk35 11/12**.
- Sin regresión: bancos A–K con resultados idénticos a tk34 tarea por tarea; banco L 14/16 igual; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 12 salidas al azar con 1/2/3 entradas: no inventa reglas; peor caso sin solución prácticamente igual (2 entradas 1,92 s -> 1,95 s); rollback de `tk_ca` restaura la regla 2D; QEMU BIOS OK (`5a²+3b+40`, 3 4 -> 97). Imagen: 13930 palabras (límite 16384).
- Auditoría: aprobado por la otra IA. Observó que los buffers `DQA/DQB` (0xEC00..0xEC3F) se solapaban con el final de `SGB` (hasta 0xEC3F); no fallaba porque `tk_segunda` solo corre con 1 entrada y `td_q2` con 2, pero se movieron a 0xEC60/0xEC80 y se repitieron todas las mediciones (resultados idénticos).
- Límites: sin multiplicadores negativos (`b² - 3a + 200` no se encuentra), sin 3 términos (`a*b + a + b` sigue por `tk_dos`), sin módulo, solo 2 entradas. Quedan sin resolver `max-min de 3`, `mediana de 3` y `max + 2*min` (necesitan selectores dentro de `tk_dos`; se descartó una pasada a medida).
- Probado en PC real junto con tk36 (2026-12-18 14:34): las reglas de 2 términos `5a²+3b+40` y `a*b+200` salen por esta etapa.

## tk34: polinomios de una entrada por diferencias divididas (2026-12-17)
Nueva etapa `td_poly` (1 entrada), después de `td_dir` y antes de `tk_dos`. Con los 4 `x` distintos más chicos de los ejemplos de entrenamiento calcula las diferencias divididas de Newton **en enteros**, con división exacta con signo (si el resto no es 0, no es un polinomio entero). Pasa a coeficientes y emite Horner con `LD; LI; (MUL; ADDI)×grado; ST; RET` (≤ 10 palabras). Grado 2 o 3 (grado ≤1 lo resuelven otras etapas).
- Funciona con ejemplos NO consecutivos (0, 2, 5, 11...), coeficientes negativos (`2a²−5a+20`) y constantes grandes (`a³+a+999`, `1000a²`).
- Se exigen ≥ 5 ejemplos de entrenamiento (con la reserva de 2: ≥ 7 ejemplos en total); el resto de los ejemplos y los reservados comprueban el polinomio (evaluar + validar_prueba). Coeficiente principal 1..65535; los demás en [−32768, 32767].
- La regla se muestra como `y = ((2*a - 3)*a)*a + 4` (forma de Horner). El rollback de `tk_ca` también restaura sus coeficientes.
- Medición: banco J (16 polinomios 1D, escrito antes de implementar): tk33 10/16 -> **tk34 16/16**. Banco K (12 polinomios nuevos con coeficientes negativos y constantes grandes): tk33 5/12 -> **tk34 12/12**.
- Sin regresión: bancos A–I idénticos a tk33; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; 12 salidas al azar con 1/2/3 entradas: no inventa reglas (1,1 / 1,7 / 3,7 s); QEMU BIOS OK (`2a³−3a²+4`, 8 -> 836).
- Límites: solo 1 entrada; coeficientes racionales (`a(a+1)/2`) no entran (los cubren otras etapas); no maneja salidas negativas. Imagen: 13548 palabras.
- **Probado en PC real (2026-12-17):** `3a²+7a+11` con ejemplos 0..7 (consecutivos): regla `y = (3*a + 7)*a + 11`, 9 -> 317 y 10 -> 381, sin preguntas de más. (Los ejemplos no consecutivos solo se probaron en QEMU.)

## tk33: correcciones de la auditoría de tk32 (2026-12-17)
Una revisión encontró un bug real en tk32 y se corrigió en esta versión:
- **Bug:** la segunda opinión llamaba a `td_cond2` sin haber armado la tabla de pasos simples (`TD_NO`, `TD_NC`, `TDD`, `TDT`) que solo construía `tk_dos`; funcionaba sobre tablas vacías o viejas. No se vio en `a>5` porque ahí la competidora aparecía antes (búsqueda voraz). **Arreglo:** esa construcción se separó de `tk_dos` en la subrutina `td_build` y se llama también desde `tk_segunda`. Además tk_dos sigue igual (misma imagen de resultados en los bancos).
- Efecto de arreglarlo: `td_cond2` ahora sí encuentra competidoras, y aparecieron preguntas de más en reglas periódicas correctas (`a mod 4`, `a div 3 * 3`, múltiplo de 3). Se limitó: máximo **2 sugerencias de segunda opinión por sesión**, y **no se pone en duda una regla de un solo módulo** (`c0 ADD c0`, etc.; sin esto `doble` con 4 ejemplos preguntaba).
- Rollback de `tk_ca`: ahora también se restauran `DR_M1, DR_M2, DR_C, DR_P, DR_MD`, así una regla deducida vieja se vuelve a mostrar con sus propios coeficientes.
- La sugerencia se acota a 59999 (máximo del teclado).
- Medición (usuario simulado, A–H, 192 tareas): **183 generalizan** (igual que tk32); 26 preguntas en 16 tareas (la mayoría umbrales). Sin regresión: A–I iguales, `probar.sh` 9/9 idéntico a tk30, TECLADO=0 == v6.2, MODO=1, QEMU OK; peor caso sin solución sin cambio (1,2 / 1,7 / 3,5 s).
- Límite: las 4 tareas periódicas siguen recibiendo 1 pregunta innecesaria (la respuesta confirma la regla, no la cambia).
- NO probado todavía en PC real.

## tk32: segunda opinión para empates entre reglas distintas (2026-12-17)
Con 1 entrada, cuando la regla se encuentra en la primera pasada (constantes 0..3), el sistema busca una **regla competidora**: primero la búsqueda voraz con constantes 0..15 y, si no da una distinta, el condicional `si a<k: E1 sino E2`. Si existe y las dos difieren en algún punto de `0..max(x)+4`, sugiere ese punto (de preferencia fuera del rango observado): `(ojo: ... Probame con X ...)`. Se resuelve igual que en tk31 (el resultado de X pasa a ser un ejemplo).
- Caso típico: `a>5` con ejemplos 0..11: la primera regla es `(a+2)>>3` o `(a>>1)/3`; la competidora vale 1 en 15 y la otra 2. Sin esta etapa el sistema nunca lo notaba.
- Costo: solo corre cuando ya hay regla y nin=1; con regla clara (2a+1) +0,01 s; peor caso sin solución sin cambio (1 ent 1,1 s; 2 ent 1,7 s; 3 ent 3,6 s).
- Limpieza de tk31: `DR_SHOW` y `TK_HINT` se restauran si la búsqueda de `tk_ca` falla (la regla vieja vuelve con su sugerencia y su texto); se quitó un `JMP` muerto en `tk_conf`.
- Medición (usuario simulado, bancos A–H, 192 tareas): tk30 176 -> tk31 182 -> **tk32 183** generalizan; 12 tareas con pregunta, 22 preguntas. Sin regresión: A–I igual que tk31, `probar.sh` 9/9, TECLADO=0 == v6.2, MODO=1 == v6.2 con MODO=1, QEMU BIOS OK (`a>5`: sugiere 15).
- Límite honesto: solo ve competidoras de esas dos familias; empates entre reglas de la misma pasada siguen sin detectarse.
- NO probado todavía en PC real.

## tk31: pregunta activa para umbrales + texto de las reglas deducidas (2026-12-17)
- **Pregunta activa (1 entrada, condiciones `a<k`).** Cuando la regla encontrada es `si a<k: A sino B` y entre el mayor `a` que cumple y el menor que no hay hueco (el umbral podría estar en varios sitios), el sistema lo dice: `(ojo: con estos ejemplos tengo mas de una regla posible. Probame con X para ver cual es la correcta.)`. Si probás justo X (con Enter si acierta, o escribiendo el resultado correcto si no), ese resultado se agrega como ejemplo y se busca de nuevo, aunque la regla actual acertara; se repite hasta cerrar el hueco (máx. 20 ejemplos).
- Las reglas deducidas por tk30 ahora se muestran como `y = 7*a + 340`, `y = (4*a + b) mod 29`, `y = a xor 200` (antes `c0 ? c...`). Comentario `+3` corregido a `+8`.
- Nota: `td_dir` no corre con exactamente 6 ejemplos iniciales (2 reservados -> 4 de entrenamiento < 5); entra desde 7.
- Medición (usuario simulado que prueba lo sugerido y corrige): bancos A–H, 192 tareas: **176 -> 182** generalizan (11 tareas con hueco, 21 preguntas en total, 1–3 por tarea). Las otras 10 fallas no son de umbral.
- Sin regresión: bancos A–I idénticos a tk30 cuando no se atiende la sugerencia; `probar.sh` 9/9 igual; TECLADO=0 == v6.2; MODO=1 == v6.2 con MODO=1; QEMU BIOS OK.
- NO probado todavía en PC real.

## tk30: constantes y módulo deducidos de los datos (2026-12-17)
Primera etapa de "analizar primero, construir después" dentro del kernel (viene del prototipo aparte `prototipo_directo`). Último recurso antes de los pares (solo 1 o 2 entradas): en vez de probar constantes una por una (techo 15), las DEDUCE del primer ejemplo y verifica con los demás.
- `y = m1*a + m2*b + c`: c = y0 − m1·a0 − m2·b0 (con signo, hasta ±32767). Solo se recorren multiplicadores chicos (1 entrada: 1..1023; 2 entradas: 0..63 cada uno).
- `y = (m1*a + m2*b + c) mod P`: P se lee de los datos, entre max(y)+1 y max(y)+8.
- `y = a xor k` (1 entrada): k = y0 xor a0.
- Módulo de 5..9 palabras; pasa `verificar`, `evaluar` y los ejemplos reservados. No se guarda en la memoria (cosmético: el texto del módulo se muestra como `c0 ? c...`, la regla funciona).
- Costo (peor caso sin solución): sin cambio medible (1 entrada 1,1 s; 2 entradas 1,8 s; 3 entradas 3,6 s).
- TECLADO=0 idéntico a v6.2; MODO=1 idéntico al MODO=1 de v6.2 (nota: el archivo viejo `m1v3.img` ya no coincide ni con v6.2 ni con tk29, así que se compara contra la construcción de v6.2); `probar.sh` 9/9 igual; bancos A–H idénticos a tk29 (sin regresión); QEMU (BIOS) OK con `a*7+340 -> 10 = 410`.
- **Banco I (16 tareas con constantes grandes: a+340, a*7+340, a mod 23, (a*13+5) mod 31, a xor 200, (a+b*3) mod 17, ...): tk29 2/16 -> tk30 16/16.** Banco escrito antes de medir; el rango de P (+8) se amplió después de ver 2 fallos con +3.
- NO probado todavía en PC real.

## tk29: condicionales de una entrada con ramas ricas (2026-12-17)
Último recurso (después de todo lo anterior, solo con 1 entrada): `si (condición) E1 sino E2`, donde cada rama es una constante (0..15), un paso o una cadena de hasta 2 pasos sobre `a`, y la condición es `impar`, `a<k` o `a==k` (o su inversa). Resuelve `collatz` (si impar 3a+1, si no a/2), `si a>5: a-5 sino 5`, `si impar: 2a+1 sino a/2`, `si a>12: 12 sino a+1`.
- Se enumeran una sola vez todas las expresiones distintas (tabla + huellas, como en la cadena de 3 pasos) y cada una se prueba como rama contra las 66 condiciones; cuando una condición tiene las dos ramas, se arma un módulo de <=14 palabras (usa instrucciones con inmediato: restar k = sumar -k), pasa `verificar`, `evaluar` y los ejemplos reservados.
- No se guarda en la memoria. Con salidas al azar (sin regla) no inventa reglas (0 de 8 falsas).
- Costo (peor caso sin solución, 1 entrada): 0,85 -> 1,08 s; 2 y 3 entradas sin cambios.
- TECLADO=0 idéntico a v6.2, MODO=1 idéntico a v3; `probar.sh` 9/9 igual que tk25; bancos sin regresión.
- **Conjunto G (24 tareas nuevas, 8 por tramos): tk28 17/24 -> tk29 21/24 generalizan.** Quedan: `si a==3: 9 sino a` (no encontrada) y dos con umbral mal ubicado (5/6).
- NO probado todavía en PC real.

## tk28: c6 y c7 como operandos de los pasos 2 y 3 (2026-12-16)
En la cadena de 3 pasos de tk27 el primer paso ahora se guarda en `c6`, el segundo paso lee `c6` y puede usar como operando una entrada, una constante o `c6` (el resultado del paso 1); el tercero lee `c7` y puede usar además `c7` (el valor actual). Resuelve `(a+1)^3` (`c6=a+1; c7=c6*c6; c7=c7*c6`), `(a+b)*(a+b+1)`, `(a+b+1)^2`, `(a+b+2)^2`.
- Costo: prácticamente igual a tk27 (2 entradas 2,1 s peor caso sin solución; 1 entrada 0,87 s); solo se agregan 3 operandos (filas `c6` y `c7` en la tabla de operandos).
- TECLADO=0 idéntico a v6.2, MODO=1 idéntico a v3; `probar.sh` 9/9 igual que tk25; bancos sin regresión (A 20/24, B 23/24, C 21/24, D 22/24).
- **Conjunto E (ya usado): tk27 21/24 -> tk28 23/24. Conjunto F (24 tareas nuevas): tk27 22/24 -> tk28 24/24 generalizan.**
- NO probado todavía en PC real.

## tk27: cadenas de 3 pasos con tablas (2026-12-16)
Último recurso nuevo (después de los pares y del condicional): `paso 1 ; c7 OP2 x ; c7 OP3 y`, con x e y entradas o constantes. Resuelve `a^3-a`, `(3a+b) mod 7`, `a*a*a+a`, etc.
- Los pasos de 1 operación se calculan una vez sobre los ejemplos (tabla). Para el segundo paso se calcula el vector resultante y se lo compara por una huella (hash) contra un conjunto de 8192 huellas: si ya se vio, no se vuelve a explorar (descarte de resultados repetidos). Solo los vectores nuevos prueban un tercer paso, primero en el ejemplo 0 y después en todos.
- Cada módulo se verifica antes de instalarse; la regla se comprueba con `evaluar` y con los ejemplos reservados. No se guarda en la memoria (3 módulos).
- Con 3 entradas y constantes 0..15 no se corre (demasiado caro); sí con constantes 0..3.
- Costo (peor caso sin solución, 12 ejemplos, simulador): 2 entradas 1,5 -> 2,2 s; 1 entrada 0,63 -> 0,89 s.
- TECLADO=0 idéntico a v6.2, MODO=1 idéntico a v3; `probar.sh` 9 casos idénticos a tk25; bancos sin regresión; held-out A 19 -> 20/24, B 23/24, C 20 -> 21/24, D 21 -> 22/24.
- **Conjunto E (24 tareas nuevas): tk26 18/24 -> tk27 21/24 generalizan.** Siguen sin solución: `(a+b)*(a+b+1)`, `(a+1)^3`, y `si a<8: a+10 sino a*2` sobreajusta (5/6).
- NO probado todavía en PC real.

## tk26: segundo resultado intermedio y condicionales de una entrada (2026-12-16)
Dos búsquedas nuevas, solo como último recurso (si todo lo anterior no encuentra regla) y todo bajo `.if TECLADO`:
- **Dos pasos independientes que se combinan:** `c6 = A(entradas) ; c7 = B(entradas) ; c7 = c7 OP c6`, con A y B pasos simples (`entrada OP entrada/constante`). Resuelve `(a+b)*(a+1)`, `a div 3 + a mod 3`, `a*b+c*c`. Se calcula una sola vez el valor de cada paso sobre los ejemplos (tabla en RAM desde 0x8200) y se cruzan de a pares sin ejecutar la máquina; solo el par que acierta se instala (cada módulo pasa por `verificar`) y se comprueba (incluidos los ejemplos reservados). No se guarda en la memoria (3 módulos).
- **Condicional de una entrada:** `si (impar | a<k | a==k) A sino B` con A y B pasos simples (`a OP a/constante`). Resuelve p. ej. `si par: a/2 sino a+1`.
- No cubre: `rango de 3`, `max+2*min` (necesitan máx/mín), `a^3-a`, `collatz`.
- Costo (peor caso sin solución, 12 ejemplos, simulador): 3 entradas 3,4 s -> 3,6 s; 2 entradas 1,4 -> 1,5 s; 1 entrada 0,59 -> 0,63 s.
- Verificado: TECLADO=0 idéntico a v6.2 y MODO=1 idéntico a v3 (`cmp`); las 9 pruebas de `probar.sh` idénticas a tk25; bancos sin regresión (humano 24/25, condicionales 6/8, profundas 14/14 válidas, held-out A 19/24, B 22->23/24).
- Conjunto C (ya usado para decidir): 16/24 -> 20/24. **Conjunto D (24 tareas nuevas, escritas después): tk25 16/24 -> tk26 21/24 generalizan 6/6.** Siguen sin solución en D: `collatz`, `(3a+b) mod 7`, `si a>5: a-5 sino 5`.
- QEMU con el hardware: `(a+b)*(a+1)` y `si par: a/2 sino a+1` correctos. NO probado todavía en PC real.

## Antes: cómo era el modo teclado hasta tk25

Kernel v6.2 + una bandera nueva `-D TECLADO=1` (sobre MODO=0). Con TECLADO=0 (por defecto) la imagen es BYTE A BYTE igual a la v6.2; MODO=1 sigue igual a v3.

### Qué hace
1. Pregunta cuántas entradas tiene tu problema (1, 2 o 3).
2. Le vas dando ejemplos, uno por línea: las entradas y después la salida (ej. `3 5 16`). Mínimo 3, máximo 20. Enter vacío = listo.
3. Guarda los ejemplos como una misión (MGEN) y la resuelve con el MISMO buscador de siempre (voraz + pares + piezas levantadas).
4. Si encuentra una regla, la muestra y después te deja probarla con entradas nuevas (`= resultado`). Si no, dice que no encontró.
5. **Corrección por contraejemplos:** después de cada prueba pregunta `Es correcto?`. Enter = sí. Si escribís la salida correcta, la agrega a los ejemplos (máx. 20) y busca de nuevo. Si con ese ejemplo no hay regla (por ejemplo, contradice uno anterior), lo descarta y restaura la regla anterior desde una copia (sin buscar de nuevo, así que es determinista). Si lo que escribís coincide con lo que dio el sistema, no cambia nada.
Los números son decimales sin signo (hasta 59999). Un `-` se rechaza con aviso (no hay negativos), igual que un número de 60000 o más y una línea con más números de los pedidos (también en la pregunta de cuántas entradas). Backspace borra; cualquier otro carácter separa números.

### Cómo se prueba
Simulador:  `gcc -O2 -o maquina_k maquina.c` y `./maquina_k disco_teclado.img` (escribís por la terminal). Sin teclado interactivo: `./maquina_k disco_teclado.img --teclas $'2\n1 2 3\n2 3 7\n3 3 10\n0 5 1\n\n6 7\n\n'`
QEMU (hardware): `qemu-system-i386 -drive file=arranque_teclado.img,format=raw -m 32` y tecleás en la ventana.
Construir: `python3 ensamblador.py kernel.asm disco_teclado.img -D TECLADO=1`; para PC usar `build.sh` de `teclado_hw_x86/` sobre ese disco.

### Probado
- `y = 2x` (1 entrada): `c0 MUL 2`. `a*b+1` (2 entradas, 3 ejemplos de 6): `c0 MUL c1`, `c7 ADD 1`; con 6 7 da 43.
- Ejemplos contradictorios: dice que no encontró regla.
- Línea mal escrita (letras, cantidad de números equivocada), Backspace, y cierre de la entrada: se manejan sin colgarse.
- Contraejemplo: 3 ejemplos `1 1 2 / 2 2 4 / 3 3 6` dan `c0 ADD c0`; probando `5 3` da 10, se corrige a 8, y la nueva regla (podada) es solo `c0 ADD c1`. Contraejemplo contradictorio: se restaura `c0 MUL 3`. Parser: `-1`, `2 99`, `1 2 3 4 5` y `60000` en la pregunta de entradas, y `-5` en la corrección (un solo aviso). Igual en QEMU con el hardware.
- QEMU con el hardware (BIOS real de QEMU, teclas con `sendkey`): mismo resultado, y apaga solo al terminar.
- TECLADO=0 idéntica a v6.2 (13268 palabras); MODO=1 idéntica a v3.

### Bucles (etapa 3)
La biblioteca de piezas arranca con cuatro piezas extra en este modo (`siempre 1`, `impar`, `suma`, `producto`), con lo que el buscador existente (`enum_bucle`) ya arma bucles: `1+2+...+x`, factorial, suma de impares hasta x. Límite del verificador: el contador cuenta hasta 15 (`x & 15`, el máximo que acepta el verificador; en este modo `BUCLE_M = 15`, en los demás sigue 7) y solo con 1 entrada; con números mayores el resultado es incorrecto y el programa avisa si la regla trae un bucle y probás una entrada mayor a 15. Los ejemplos con entrada mayor a 15 hacen que no se encuentre la regla. El factorial solo se puede ejemplificar hasta 8 (40320), porque el parser acepta números hasta 59999.

### Memoria entre sesiones
- Al terminar (Enter vacío en "Probame" o Ctrl-D), si **confirmaste** la regla (probaste una entrada y respondiste Enter, o tu corrección coincidió), el sistema guarda en el disco las reglas simples que aprendió. La próxima vez dice "Recuerdo N regla(s)...". Una regla nueva o corregida hay que volver a confirmarla. Si salís sin confirmar, no guarda nada.
- **Qué se puede recordar:** solo reglas de 1 o 2 entradas y de 1 o 2 pasos (por ej. `2x+1`, `x*x+x`). No se recuerdan los selectores (`máx`), los bucles (`factorial`) ni las reglas de 3 entradas. Hay lugar para 6 reglas aprendidas; desde tk49, cuando se llena, una regla nueva entra igual y se olvida la que hacía más tiempo que no se usaba (las de fábrica no se tocan).
- Formato propio (`TMAGIC`): un disco de acertijos o de misiones no se confunde con éste. Se guarda en los sectores 128..131 **del mismo archivo de disco**: usá una copia (`cp disco_teclado.img mi_memoria.img`) y siempre el mismo archivo para que recuerde. Para que olvide todo: volvé a copiar el disco original.
- `./probar.sh` trabaja en una copia temporal, así que no toca `disco_teclado.img`. `./probar.sh memoria` muestra dos sesiones seguidas, `./probar.sh reconoce`, dos sesiones donde la segunda reconoce la regla de la memoria (tk50), y `./probar.sh metodos`, tres sesiones donde la tercera prueba primero el método que le sirvió (tk51).
- **Sí mejora la búsqueda, en problemas de 2 o 3 entradas:** si en una sesión le enseñás y confirmás el cubo `x*x*x` (1 entrada, 8 ejemplos: 1 1 / 2 8 / 3 27 / ... / 8 512), en la siguiente puede resolver `a³ + b³` (2 entradas), que sin esa memoria no encuentra. Como pieza dentro de otra regla solo sirve con 2 o 3 entradas (esos operadores no corren con 1 entrada).
- **Desde tk50 reconoce las reglas que ya aprendió** (1 o 2 entradas, con 6 ejemplos o más): antes de buscar prueba las aprendidas, de la más reciente a la más vieja, y si una cumple todos tus ejemplos la usa sin buscar y lo dice: `(ya la conocia: la aprendi en una sesion anterior y cumple todos tus ejemplos)`. Si la confirmás, pasa a ser la más reciente (`[ya la recordaba]`).
- **Desde tk51 también recuerda qué método le sirvió** (las últimas 8 reglas confirmadas con 6 ejemplos o más). Si los métodos que deducen la regla de los datos (constantes grandes, polinomios, tres entradas, tablas que se repiten) vienen ganando, los prueba primero y lo dice: `(la encontre rapido: probe primero los metodos que mas te sirvieron ultimamente)`. Eso sirve aunque la regla no se pueda guardar.
- De fábrica ya conoce el cuadrado (`x*x`), el doble, el impar y "es par", por eso `a*a + b*b` y "cuántos de 3 son pares" salen sin memoria.
- Si confirmás una regla que no se puede recordar (o ya estaba), lo dice y no escribe en el disco.

### Límites
- **Ejemplos reservados:** con 6 ejemplos o más, el sistema reserva 2 (el 2º y uno del medio) y no los usa para buscar. Si una regla encaja con los demás pero falla en esos 2, la descarta (memorizó) y prueba otra; si encuentra una, lo dice. Los contraejemplos que corregís después van siempre al entrenamiento.
- Con menos de 6 ejemplos no se reserva nada y una regla puede encajar con tus ejemplos y fallar con otros (con 4 ejemplos de `a+b+c` inventa una cadena de 4 pasos que da 6 para `1 1 1`). Dá 6 o más ejemplos variados (con ceros y repetidos) y probala con entradas nuevas. **Medido con 25 tareas (`banco_tareas_humanas.py`): con 12 ejemplos variados aciertan 24 de 25 (falla la mediana de 3).** Si es posible, dá unos 12.
- Nuevo: una pieza **si/entonces** (`cond ? A : B`) en un solo módulo: cubre `|a-b|`, `max(a-b,0)` y reglas como "si a<b: a+b, si no a-b".
- Búsqueda de dos pasos: además de `cadena + cadena`, ahora también prueba `selector máx/mín + paso` (por ej. `max(a-b, 0)` como `máx(a,b) - b`).
- Memoria entre sesiones: guarda en el disco las reglas de 1-2 entradas y 1-2 pasos que aprende (la biblioteca tiene lugar para 6 aprendidas) y las reutiliza.
- Un paso puede usar el resultado parcial como segundo operando (`c7 OP c7`): cuadrados y potencias como `(a+b)^2` o `a^4`.
- Un primer paso puede ser "combinar todas las entradas" (suma, producto, resta de f(a) y f(b)...), así salen el promedio de 3 (`(a+b+c)/3`) y `(a-b)*(a+b)` (como `a*a - b*b`).
- Medido con 16 tareas más profundas (sin contar las de 4 entradas, que el modo teclado no admite): 14 de 14.
- Constantes: busca primero con constantes 0..3 y, solo si no encuentra regla, repite con constantes 0..15 (así `a mod 5`, `a*b mod 7` salen, y una regla simple no pierde contra una casual). Medido con dos conjuntos de 24 tareas nuevas, que no se usaron para ajustar nada: 19 de 24 y 22 de 24 generalizan (sin las constantes grandes: 17 y 16).
- Con pocos ejemplos puede encontrar una regla que encaja por casualidad (p. ej. `(a+2)>>3` para "a mayor que 5" con ejemplos de 0 a 12). Dá ejemplos variados, incluidos los extremos, y probala con entradas nuevas. Con menos de 6 ejemplos el sistema no reserva ninguno para comprobar la regla, y por eso **no la guarda en la memoria** (dice `[no la guardo: ...]`).
- Sin números negativos.
- Solo usa el buscador voraz (cadenas, selectores, comparaciones, pares, bucles con las piezas de la biblioteca). Las reglas se podan (`podar`) para quitar pasos que no sirven.
- Probado en un PC real (BIOS x86, desde pendrive): modo teclado y memoria entre sesiones con tk16, y la pieza si/entonces con tk17. tk22 también (promedio de 3, `(a-b)*(a+b)`, memoria entre sesiones). tk25 también (2026-12-16): `a mod 5` guardado, `menor` con 4 ejemplos (no se guarda), `(a+b) mod 5` guardado y recuerdo tras reiniciar.

### Para probar sin escribir nada
`./probar.sh` muestra la lista de pruebas armadas (doble, mayor, suma3, impar, menor, corregir, factorial, sumatoria); `./probar.sh mayor` corre una. Compila `maquina_k` solo cuando hace falta. `factorial` y `sumatoria` usan un bucle (hasta 15).

### Nota (eco en terminal)
En el simulador, si la entrada es una terminal, se apaga el eco de la terminal y el modo por líneas (cada tecla llega al instante y el programa hace su propio eco, con Backspace) y se restaura todo al salir. Antes cada línea tecleada aparecía dos veces. Hay que recompilar `maquina_k` (`gcc -O2 -o maquina_k maquina.c`).

### Nota (terminal, Ctrl-C y Ctrl-D)
El simulador cambia el modo de la terminal solo cuando el programa pide una tecla (los kernels que no usan teclado no la tocan). Se restaura al salir, con Ctrl-C/kill (manejador de SIGINT/SIGTERM/SIGHUP) y con cierre normal. Ctrl-D se toma como fin de la entrada. Si alguna vez la terminal queda rara: `reset` o `stty sane`.
