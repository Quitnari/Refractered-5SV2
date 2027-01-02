# Qué cambió en cada versión

La más nueva, primero. El detalle y las mediciones de cada una, en `teclado/sistema_teclado/CHANGELOG.md`.

## Modo teclado

### tk77 (2027-01-01): nadie le dice dónde está
- El robot que vive solo ya no necesita que le digan dónde está ni para dónde mira: lo calcula con lo que cree que anduvo, y lo corrige con lo que ve, en el mapa que él mismo hace. Para verlo: `./probar.sh vida 210`.
- En mundos que no había visto, 4,74 casas pasadas en 1500 acciones, y 834 de 840 vidas pasaron por lo menos una. Apretando al azar: 0,00. Diciéndole dónde está: 7,62.
- Si lo levantan y lo dejan en otro lado, se da cuenta y busca dónde está.
- Con motores, ya casi no cree que le cambiaron un botón cuando no fue así.

Detalle en `teclado/sistema_teclado/CHANGELOG.md`.

### tk76 (2027-01-01): el robot que vive solo, con motores
- El cuerpo ya no tiene que ser perfecto: cada botón lleva una fuerza, no arranca con poca, no da siempre lo mismo, y el piso puede resbalar. Descubre qué mueve cada uno y cuánto, mientras vive. Para verlo: `./probar.sh vida 107`.
- En mundos que no había visto, 7,38 casas pasadas en 1500 acciones, y en los 280 pasó por lo menos una. Apretando al azar: 0,03.
- Si le cambian un motor de botón, lo busca y sigue con lo que sabía.
- Anduvo en una PC real, y ahí apareció una casa sin salida a los 44.679 botones. Arreglado: todas las casas tienen solución, y en vidas de 45.000 botones ya no se traba (174,8 casas; antes, 100,5).

Detalle en `teclado/sistema_teclado/CHANGELOG.md`.

### tk75 (2027-01-01): un robot que vive solo
- Un modo para mirar: `./probar.sh vida`. Nadie le dice qué hace cada botón, ni qué es cada cosa, ni qué hay que hacer. Prueba, saca las leyes, se carga, abre puertas, arma herramientas, y cuando una casa ya no le interesa se va a otra.
- En mundos que no había visto, 7,21 casas pasadas en 1500 botones, y en los 320 pasó por lo menos una. Apretando al azar: 0,03.
- Se lo puede molestar (cambiarle botones, moverle el cargador, ponerle una pared): se da cuenta y lo aprende de nuevo. Sigue otro día donde quedó.
- Lo que aprende con números ahora se acumula mejor: en series donde cada cosa se hace sobre la anterior, llegan al sexto piso 14 de 16 (antes, 4 de 16).

Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/CHANGELOG.md`.

### tk74 (2026-12-31): un robot que se acuerda de lo que hizo, aunque mida con error
- Si lo que avanza depende de lo que hizo antes (patina, lleva envión, se cansa, se le va la batería, arranca en frío, arrastra), lo descubre solo y lo aprende, con unas 12 pruebas. Con cuerpos que no había visto, midiendo con error: 534 de 560 metas a la primera (tk73: 155 de 560).
- También con números que no son redondos, y en otras escalas: una perilla hasta 255, y lo que avanza en milímetros.
- Cada vez que se mueve ajusta un poco los números. Cuando ya no se acuerda de todo, o si le conviene, pide descansar.
- Con una lista: dos cuentas, cada una con su número ("35 por día y 3 por kilómetro"): 98 de 100, ninguna equivocada (tk73: 1).
- Antes de quedarse con una regla que puede dar menos que 0, pregunta qué pasa ahí.

`./probar.sh recuerda` y `./probar.sh viatico` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/CHANGELOG.md`.

### tk73 (2026-12-31): una lista con dos casos, y cinco arreglos
- "Si el total pasa de 100, 10% menos": con cinco ejemplos encuentra los dos casos, qué los separa y dónde está el corte. Con cosas que no había visto: 190 de 200, 1 equivocada (tk72 hacía 5).
- Si después cambia el descuento o el corte, "no", y lo aprende de nuevo.
- No pregunta más allá de donde la regla vale (un bucle cuenta hasta 15), ni algo que no se puede contestar.
- El simulador guarda en el momento: con Ctrl-C no se pierde lo aprendido.
- El banco de 25 tareas repetía ejemplos en las preguntas. Rehecho, con datos que nadie usó: 25 de 25 tareas, y 720 de 720 datos nuevos, en 5 semillas.
- README cortos. La historia quedó en los `CHANGELOG.md`.

`./probar.sh condicion` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/CHANGELOG.md`.

### tk72 (2026-12-31): cosas que se hacen con una lista
- El total, el promedio, cuántos pasan de 6, las horas extra: se le dan unas listas con lo que tiene que dar, y encuentra la cuenta. No las trae hechas: las arma combinando piezas, y las verifica antes de correrlas.
- Semillas ciegas: 178 de 200, y 5 equivocadas con cosas al azar (con una tabla de 21 cuentas fijas: 93 de 200, y 9 equivocadas).
- El programa ahora sigue detrás de lo que se guarda: para actualizar un pendrive sin borrar lo aprendido hacen falta dos `dd` (están en el README de `sistema_teclado`).

`./probar.sh lista` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk71 (2026-12-31): un robot con dos motores, en un cuarto
- Aprende solo a girar para cada lado y a ir derecho (los motores no son iguales), cada cosa cuando le hace falta, y va a donde le digan llevando la cuenta de dónde está.
- Banco nuevo (ciego, 120 cuartos): llegó a 2380 de 2400 metas, contando las de después de que le cambiaran una rueda sin avisar; una vez que aprendió, unas 3 acciones por meta (probando a ciegas, unas 10).
- Si cambia una rueda, se da cuenta de cuál es y la aprende de nuevo.

`./probar.sh robot4` y `cuarto` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk70 (2026-12-30): medir con error, y un arreglo en el verificador
- Si ninguna regla da justo porque los ejemplos son medidas, propone la cuenta más sencilla que pasa cerca, y desde ahí tolera ese error. Vale para una persona y para el robot.
- Banco nuevo (ciego), con medidas que erran 1 a 3%: el robot llegó a 956 de 960 metas (tk69 aprendía 1 de 24 mundos), y una persona pudo enseñarle 59 de 60 cosas medidas (tk69: ninguna).
- El verificador dejaba pasar un bucle que no termina. Arreglado, y agregado a la autoprueba.

`./probar.sh vela` y `robot3` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk69 (2026-12-30): un robot que aprende probando
- `robot`: prueba fuerzas, mira cuánto avanzó y arma la regla él mismo; después llega a las marcas que le dan. Nadie le contesta nada.
- Si le cambian el piso o la batería sin avisarle, se da cuenta y aprende de nuevo.
- En el banco nuevo (ciego): en 22 de 24 mundos que no conocía llegó a las 8 marcas a la primera, después de unas 9,9 pruebas. Corregido lo que falló, en 72 de 72 mundos nuevos.

`./probar.sh robot`, `robot2` y `cuerpo` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk68 (2026-12-30): misiones grandes hechas de misiones chicas
- `total = alquiler + luz`: junta lo que sabe; si le falta una parte, la pide y sigue; si algo está mal, encuentra cuál y la corrige.
- Con ejemplos solos (hasta 6 datos) se da cuenta de cómo se arma con lo que ya sabe, y se da cuenta de que algo cambió.
- Ya no hay que apagar entre una cosa y otra. Y hace menos preguntas.
- En el banco nuevo (ciego): 16 de 16 cuentas escritas, 8 de 8 con una parte que faltaba, 7 de 8 con algo mal y corregido, y 13 de 14 armadas con ejemplos solos, sin ninguna mal.

`./probar.sh grande`, `cambio` y `armar` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk67 (2026-12-30): aprende la forma, no solo los números
- Una cuenta parecida a otra que ya sabe, con otros números, sale con menos ejemplos y menos preguntas.
- Viene entrenado: trae 135 formas, casi todas aprendidas por él mismo con las tareas viejas.
- En el banco nuevo (ciego): 27 → 29 de 30 tareas, 7,9 → 6,4 preguntas y la mitad de los pasos; y una parecida a otra que ya sabe, con solo 3 ejemplos, 9 → 11 de 12.

`./probar.sh forma` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk66 (2026-12-29): misiones con nombre
- Lo que se le enseña se guarda con un nombre, y otro día alcanza con escribirlo para usarlo, sin ejemplos.
- Se corrige usándolo: "no", y cuánto tenía que dar; busca la regla que cumple todo y la guarda con el mismo nombre.
- Con 5 ejemplos pregunta también al revés ("a - b" o la distancia entre los dos).

`./probar.sh nombre` y `./probar.sh corrige` lo muestran. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk65 (2026-12-27): con 5 ejemplos alcanza
- Con pocos ejemplos escritos, lo demás lo pregunta él: "con 37 me da 720. Esta bien?" (Enter), o "Cuanto da con 37?".
- Elige las entradas donde la regla se puede equivocar, y busca una segunda opinión antes de terminar.
- La máquina (`maquina.c` y `hw.c`), dos veces más rápida.

`./probar.sh charla` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk64 (2026-12-27): el ejemplo mal escrito
- Si un ejemplo está mal escrito, se da cuenta, dice cuál es y qué le da a él, y deja corregirlo.
- Topes y pisos (`min(..., 900)`) sobre cuentas de varios pasos.

`./probar.sh malescrito` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk63 (2026-12-27): practicar solo
- Lo que no puede resolver queda guardado como pendiente: sigue probando solo, y vuelve a probar cuando aprende algo nuevo.
- Lo que aprende pasa a ser un paso más para armar reglas más largas.
- La máquina (`maquina.c`, `hw.c`): escribir en CLOCK lo pone en cero, para poder practicar sin reiniciar.

`./probar.sh practica` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk62 (2026-12-26): métodos propios
- Cuando ningún método sirve, el sistema arma uno nuevo (parte un número, junta dos entradas y vuelve a buscar), lo pone a prueba escondiendo ejemplos y, si la persona confirma, lo guarda y lo reusa en otros problemas.
- Los métodos que ya tiene le sirven de piezas para armar otros más largos.

`./probar.sh metodo` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk61 (2026-12-25): piezas adentro de piezas
- Una regla armada con otra ya aprendida sirve para armar una tercera: impuesto por tramos, lo que queda del sueldo, eso por b sueldos.
- El programa ocupa menos: 15221 palabras (quedan 1163 libres).

`./probar.sh cadena` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk60 (2026-12-25): lo aprendido, con las entradas en otro orden
- Una regla aprendida como (horas, precio) sirve también con los datos como (precio, horas) o adentro de un problema de 3 entradas.
- Frenos a las reglas casuales que aparecían con la memoria llena y números chicos.

`./probar.sh orden` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk59 (2026-12-25): la misma memoria, más reglas
- Las reglas largas se guardan compactas (la cuenta, sin sus módulos): entran unas 10 donde entraban 2 a 4, sin cambiar el tamaño del disco.
- Las que ya estaban guardadas se convierten solas al arrancar.

`./probar.sh muchas` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk58 (2026-12-25): lo aprendido sirve de pieza para reglas nuevas
- Las reglas largas que ya aprendió (horas extra, descuentos, impuestos por tramos) se usan para armar otras: "horas extra menos c% de aportes", "lo que queda después del impuesto".
- La muestra con su pieza: `uso una regla que ya sabia (x = ...)` y después `y = x - x*c/100`.

`./probar.sh pieza` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk57 (2026-12-25): tarifas por tramos y más lugar
- Encuentra tarifas que cambian solo en lo que pasa de un corte: horas extra, "desde 10 unidades, a mitad de precio". El corte sale solo, sin preguntar.
- Los condicionales y topes con 1 entrada salen más rápido, y los topes ahora se recuerdan.
- El código ocupa menos que en tk56, aunque hace más.

`./probar.sh tarifa` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk56 (2026-12-24): condicionales con cuentas de los dos lados
- Encuentra reglas como "si a es mayor que 100, a con b% de descuento; si no, a", "envío gratis desde 500" o impuestos por tramos, con 1, 2 o 3 entradas.
- Para asegurar el corte pide probar con un ejemplo, ahora también con 2 entradas. Si la regla es el mayor o el menor de dos cuentas, la muestra como `max(...)` o `min(...)`.

`./probar.sh tramos` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk55 (2026-12-24): porcentajes y proporciones
- Encuentra reglas con porcentajes y divisiones: "15% de a", "a con b% de descuento", `9*a/5 + 32`, promedios, redondeos. Si es un porcentaje, lo dice.
- Con 1 entrada, si los ejemplos no alcanzan para elegir entre dos reglas parecidas, pide probar con un número que las distingue.

`./probar.sh porcentaje` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk54 (2026-12-23): rectas que bajan y condicionales con un corte
- Corrige un error: con reglas como `1000-3a` el sistema mostraba `(989*a + 8) mod 992`, que acertaba los ejemplos pero fallaba con a = 0. Ahora encuentra la recta, y también `50000-a`.
- Encuentra reglas de dos tramos: `si a < 40: y = a + 7; si no: y = 3*a`, `|a-50|`, tarifas con recargo. Si los ejemplos no fijan el corte, pide probar con un número del medio.

`./probar.sh cortes` lo muestra. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk53 (2026-12-23): recuerda también las reglas largas
Antes solo podía recordar reglas de 1-2 entradas y 1-2 pasos. Ahora, si una regla no entra ahí, la guarda tal como la encontró: polinomios, 3 entradas, tablas que se repiten, módulos, máximos y mínimos. La próxima vez la reconoce enseguida: `4a+7b+2c+90` pasa de 644 millones de pasos a 0,06.

El disco no cambia de tamaño y los discos viejos sirven. `./probar.sh larga` lo muestra en dos sesiones. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk52 (2026-12-23): cierra rápido y puede guardar más reglas
- Al cerrar la sesión ya no repite la búsqueda general para encontrar una forma corta de la regla: prueba directamente todas las formas de 1 y 2 pasos. `6a+11b+50` (con historial) pasa de 363 millones de pasos a 0,56.
- Como usa también las constantes de la propia regla, ahora puede guardar `a mod 23`, `(3a) mod 17`, `a xor 200` o `(a+b) mod 19`, y la próxima vez las reconoce enseguida.

`./probar.sh modulo` lo muestra en dos sesiones. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk51 (2026-12-23): aprende qué método le sirve y lo prueba primero
El sistema mejora con el uso también cuando la regla no se puede guardar:
- anota qué método encontró cada regla que confirmás (un historial de las últimas 8, en el disco);
- si tus últimas reglas las encontró un método "deducido" de los datos (constantes grandes, polinomios, tres entradas, tablas que se repiten), la próxima vez prueba primero esos métodos y te lo dice: `(la encontre rapido: probe primero los metodos que mas te sirvieron ultimamente)`;
- así es mucho más rápido: `6a+2b+9c+40` pasa de 667 millones de pasos a 1, y `29x+4321` de 128 a 0,1;
- si esos métodos no sirven, todo vuelve exactamente como estaba y busca como antes. Con un disco nuevo, sin historial, todo es idéntico a tk50.

`./probar.sh metodos` muestra tres sesiones seguidas: la tercera sale enseguida. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk50 (2026-12-23): reconoce las reglas que ya aprendió, y hay más lugar
El sistema mejora con el uso:
- si le enseñás una regla que ya aprendió en otra sesión, aunque sea con otros ejemplos, primero prueba las que tiene en la memoria. Si una cumple todos tus ejemplos, la usa sin buscarla de nuevo y te lo dice: `(ya la conocia: la aprendi en una sesion anterior y cumple todos tus ejemplos)`;
- eso es mucho más rápido: `3a+7` pasa de 10,9 millones de pasos a 0,05, y `a·(b+2)` de 23,6 a 0,06;
- lo que viene del disco pasa por el verificador antes de correr, y si ninguna aprendida sirve, busca exactamente como antes.

Además los textos del modo teclado ocupan 4 letras por palabra (directiva nueva `.empaquetar` en `ensamblador.py`). El programa baja de 14631 a 12047 palabras y quedan 4337 libres (26%). Lo que se ve en pantalla es idéntico.

El formato del disco no cambia. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk49 (2026-12-22): la memoria aprende la versión corta de cada regla y, llena, olvida la menos usada
La memoria de reglas aprende más:
- cuando la búsqueda arma una regla con pasos de más (`3a+7` como `×3 +3 +3 +1`), se guarda su versión más corta, con exactamente el mismo resultado (`×3 +7`). Así ahora se aprenden `3a+7`, `a+20`, `a·b+5`, `2(a+b)` y otras parecidas;
- con 6 reglas aprendidas, una regla nueva entra igual: se olvida la que hacía más tiempo que no se usaba. Volver a enseñar una regla cuenta como usarla. Las reglas de fábrica no se tocan nunca;
- cuando ya conocía la regla, el sistema dice "[ya la recordaba]".

El formato del disco no cambia: los discos de tk48 sirven y tk48 puede leer los de tk49. Lo que el sistema encuentra no cambia: los bancos anteriores dan la misma salida, salvo los mensajes de la memoria. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk48 (2026-12-22): el mayor o el menor de dos cuentas, tope y piso a la vez, y aviso de memoria llena
El sistema encuentra tres clases de reglas nuevas:
- el mayor o el menor de dos cuentas: `max(2a, b+5)`, `min(a+b, 2c)`, `max(a*b, a+b)`;
- un resultado con tope y piso a la vez: `a-3`, pero nunca menos de 0 ni más de 20;
- y lo muestra como fórmula: `en resumen: y = max(2*a, b + 5)`, `en resumen: y = min(max(a - 3, 0), 20)`.

Cuando la memoria ya tiene 6 reglas aprendidas, el sistema ahora dice que no guarda la nueva porque la memoria está llena. Antes decía "ya la recordaba", y eso no era cierto.

Lo que tk47 ya encontraba no cambia: los bancos anteriores dan la misma salida, salvo las reglas nuevas y las líneas `en resumen` nuevas. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk47 (2026-12-22): la regla se muestra como fórmula, y la sesión no se corta por el límite de pasos
El sistema muestra qué calcula la regla que encontró:
- `en resumen: y = a + b + c`, aunque la cadena tenga pasos de más;
- `en resumen: y = min(2*a + b, 30)`, con un tope;
- `si a es impar: y = a*3 + 1; si no: y = a/2`, en lugar de "pieza levantada de la biblioteca".

Cuando una sesión con muchas correcciones se queda sin tiempo de cálculo, el sistema lo avisa, sigue funcionando y al terminar guarda la regla confirmada. Antes la sesión se cortaba y esa regla se perdía.

Las reglas que se encuentran son las mismas que en tk46: el banco AA nuevo y los anteriores dan la misma salida, salvo las líneas nuevas. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk46 (2026-12-21): topes, pisos y lineales de 3 entradas
El sistema encuentra reglas con un tope o un piso (`min(a+1,20)`, `min(a+b,25)`, `max(a+2c-b,0)`), lineales de 3 entradas con signo (`2a+3b-c+20`) y condicionales con una rama constante grande (`si a<5: a*a sino 40`). Banco Z nuevo: 12 tareas pasan de "No encontré" a correctas; trampas sin cambios; en los bancos anteriores solo cambian 3 tareas, que ahora salen. El tope no se intenta si la sesión ya usó buena parte de su presupuesto de pasos. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk45 (2026-12-21): más espacio
El modo teclado ya no ensambla el ciclo automático de MODO=0, que nunca usaba: el kernel del modo teclado pasa de 15974 a 11671 palabras y quedan 4713 libres para métodos nuevos. No cambia nada para la persona: en 1075 sesiones de prueba la salida es idéntica byte a byte a tk44, y la memoria guardada sigue sirviendo. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk44 (2026-12-21): potencias
El sistema encuentra reglas con una potencia de base 2 a 6, como `5*3^x`, `2*3^x+10`, `3^x+2x+7`, `7*2^x+50` o `3^b+a`, aunque los ejemplos no vengan de a uno. Es el método geométrico del prototipo, metido como términos nuevos del resolvedor que el kernel ya tenía. Banco Y nuevo: las 16 tareas objetivo pasan de "No encontré" a correctas; trampas y bancos anteriores sin cambios. Con base 3 a 6 vale para x hasta 15 (después avisa). Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk43 (2026-12-20): dos entradas en cruz
Con 2 entradas, si la búsqueda normal no encuentra nada y los ejemplos forman una cruz (al menos 5 con la misma b, al menos 5 con la misma a y al menos 3 sueltos), el sistema busca una regla de 1 entrada para cada línea, G(a) y H(b), y prueba `y = G(a) + H(b) - c` o `y = G(a) · H(b) / c`; la acepta solo si acierta todos los ejemplos (los sueltos solo comprueban). Banco X nuevo: `per3(a)+b²`, `(a+1)·(b²+1)`, `per4(a)+3b` y `per3(a)·(b+2)` pasan de "No encontré" a correctas; no separables, casi cruz y azar siguen sin salir; los 20 bancos anteriores sin cambios. La cruz no se guarda en la memoria. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk42 (2026-12-20): pedir el dato que falta
Si los ejemplos de una tabla periódica no traen ninguna entrada de una clase, el sistema ya no adivina: muestra la regla que encontró y sugiere "Probame con X" con una entrada de la clase que falta; con la respuesta de la persona instala la tabla correcta. Bancos V y W: 107 -> 116 respuestas correctas de 120; los 20 bancos anteriores sin cambios y sin sugerencias nuevas. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk41 (2026-12-19): el primer método descubierto por el prototipo, en el kernel
El sistema reconoce tablas que se repiten (por ejemplo 6, 2, 9, 6, 2, 9, ...) con el método "buscar el período y repetir la tabla" que encontró el prototipo de generación de métodos. La tabla viaja empaquetada en una constante dentro de un módulo de <= 12 palabras. Banco nuevo: 7 periódicas pasan de "No encontré" a correctas; los 20 bancos anteriores sin cambios. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk40 (2026-12-18): limpieza
Se elimina `td_q2` (tk35), que quedó cubierto por `td_q3` (tk36): mismos resultados en los 20 bancos y en un barrido de 243 casos, 225 palabras de código liberadas (quedan 1417). Detalle en `teclado/sistema_teclado/README.md`.

### tk39 (2026-12-18): selectores mezclados y max/min de lo aprendido
Con 3 entradas la regla puede mezclar un selector (de las tres o de un par) con entradas sueltas: `max(a,b) + 2*c`, `max(a,b,c) - c`, `max(a,c) - min(b,c)`. Y `max`/`min` combinan piezas aprendidas en sesiones anteriores: tras enseñar `a mod 7`, sale `max(a mod 7, b mod 7)`. Banco nuevo U: 3/14 -> 12/14 y 0/10 -> 10/10; los 17 bancos anteriores sin cambios. Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk38 (2026-12-18): selector + aritmética
La regla puede ser una combinación lineal de `max`, `min` (y, con 3 entradas, de la suma): `max*2+min`, `2*max-min`, `min*2+5`, `mediana de 3` (= suma - max - min), `max-min de 3`. Con 3 entradas usa tres slots (máximo -> c5, mínimo -> c6, combinación). Banco nuevo de 18 tareas: 4/18 -> 17/18; los 17 bancos anteriores sin regresión (7 mejoras). Pendiente de prueba en PC real. Detalle en `teclado/sistema_teclado/README.md`.

### tk37 (2026-12-18): lo aprendido en una sesión ayuda en la siguiente
Una regla que el usuario enseña (por ejemplo `a xor 5` o `a mod 7`) queda guardada y, en una sesión posterior, el sistema la usa como pieza dentro de un bucle de suma (`suma de (i xor 5)` para `i = 1..a`), algo que en frío no puede resolver. Medido sobre 6 piezas: tk36 no resolvía ninguna tras aprenderla, tk37 resuelve 5 de 6 (la sexta ya se resolvía en frío). Probado con dos arranques BIOS seguidos en el mismo disco. Sin regresión en los 17 bancos anteriores. Detalle en `teclado/sistema_teclado/README.md`.

### tk36 (2026-12-18): multiplicadores negativos y hasta 3 términos
El modo teclado deduce ahora reglas con signo y hasta 3 términos entre `a`, `b`, `a*a`, `b*b`, `a*b` (por ejemplo `500 - a*a`, `300 - a*a - b`, `2*a*a + 3*b*b + 4*a*b`), con la constante sacada de los ejemplos y el último multiplicador despejado por división exacta. En un banco nuevo de 12 tareas pasó de 3/12 (tk35) a 12/12 (tk36), sin regresión en los bancos anteriores. Detalle en `teclado/sistema_teclado/README.md`.

### tk35 (2026-12-18): polinomios de 2 entradas
El modo teclado deduce ahora reglas de 2 entradas con hasta 2 términos entre `a`, `b`, `a*a`, `b*b`, `a*b` (por ejemplo `5*a*a + 3*b + 40` o `a*b + 200`), con la constante sacada de los ejemplos. En un banco nuevo de 12 polinomios 2D pasó de 5/12 (tk34) a 11/12 (tk35), sin regresión en los bancos anteriores. Límites: sin multiplicadores negativos ni 3 términos. tk34 ya está probado en PC real (`3a²+7a+11`). Detalle en `teclado/sistema_teclado/README.md`.

### Capacidades nuevas (tk26 a tk34, 2026-12-17)
El sistema encuentra la regla a partir de ejemplos (1 a 3 entradas) y, desde tk30, **la construye leyendo los datos** en vez de probar programas a ciegas cuando puede:
- tk26-tk29: reglas de dos y tres pasos con resultados intermedios (`c6`, `c7`) y condicionales (`si a<k: A sino B`, paridad, igualdad).
- tk30: constantes sin techo de 15 y `mod P` con P leído de los datos (`a*7+340`, `(a*13+5) mod 31`, `a xor 200`).
- tk31/tk32/tk33: pregunta activa. Si hay mas de una regla posible, el sistema sugiere una entrada para probar ("Probame con X"); lo que responde pasa a ser un ejemplo mas.
- tk34: polinomios de una entrada de grado 2 y 3 por diferencias divididas, con ejemplos no consecutivos y coeficientes negativos.
- Medición con tareas nuevas (usuario simulado, 192 tareas): 156 -> 183 generalizan; polinomios 1D 10/16 -> 16/16; constantes grandes 2/16 -> 16/16.
- Probado en PC real (BIOS x86, pendrive) hasta tk33; tk34 pendiente de prueba física. Detalle en `teclado/sistema_teclado/README.md`.
- Un prototipo aparte en Python (`prototipo_directo`) documenta el método "analizar primero, construir después".

## El README hasta tk72 (2026-12-16)

Cómo se usan v6, v7 y el arranque para PC, y cómo es el ensamblador por adentro.

Máquina virtual de 32 bits sin lógica en el anfitrión. Bootloader, verificador de módulos, sintetizador evolutivo, biblioteca y persistencia en disco corren en ensamblador dentro de la imagen.

### Estado actual (2026-12-16)

- **Versión vigente: v6.2** (carpeta `v6/`). Resuelve las 21 misiones fijas, pasa 22 autotests del verificador y luego inventa y resuelve misiones nuevas por su cuenta, guardando lo aprendido en el disco.
- **Port a hardware: PC x86** (carpeta `hardware_x86/`). Arranca por BIOS sin sistema operativo, en QEMU y desde una imagen de disco; la salida es idéntica a la del simulador. Probado en una PC física real, arrancando desde un pendrive.
- **Modo teclado (tk25)**: carpeta `teclado/`. Le das ejemplos por teclado y busca la regla (suma, resta, `a mod 5`, `(a+b) mod 5`, si/entonces, promedio de 3, etc.), la guarda y la recuerda tras reiniciar. Probado en una PC física real.
- `v7/` es la línea anterior del kernel (`kernel7t.asm`), conservada.

### Carpetas

- `v6/` — versión estable v6: `kernel.asm`, `ensamblador.py`, `maquina.c`, `maquina.py`, prototipos en C, pruebas y `README.md` propio. Los discos no se versionan (`*.img` está ignorado): se generan con el ensamblador.
- `hardware_x86/` — `boot.asm` (arranque BIOS), `hw.c` (la máquina sin sistema operativo), `link.ld`, `build.sh`.
- `teclado/` — modo teclado (`sistema_teclado/`), con su arranque de prueba (`teclado_hw_x86/`).
- `v7/` — `kernel7t.asm` y `disco-o.img` (línea anterior).
- `emu.py`, `maquina.c`, `ensam.py` — emulador en Python, emulador en C y ensamblador de dos pasadas (usados con `v7/`; el kernel de `v6/` usa su propio `ensamblador.py`).

### Uso: v6

Cada ejecución escribe el estado guardado sobre el `.img` pasado por argumento: usar siempre una copia.

```bash
cd v6
python3 ensamblador.py kernel.asm disco.img                                 # misiones 0..20
python3 ensamblador.py kernel.asm disco_inventor.img -D MIS_INICIO=21       # modo inventor
python3 ensamblador.py kernel.asm disco_interactivo.img -D MODO=1 -D NMIS=8 -D MAX_GEN=40
gcc -O2 -o maquina_c maquina.c
cp disco.img /tmp/d.img && ./maquina_c /tmp/d.img
```

Al final del resumen debe aparecer `misiones cumplidas: 21 de 21`. Volver a ejecutar sobre la misma imagen reanuda desde el último estado guardado.

### Uso: hardware x86

Requiere `nasm`, `gcc`, `binutils` y, para probar, `qemu-system-x86`.

```bash
cd hardware_x86
cp ../v6/disco.img .               # o cualquier disco generado como arriba
./build.sh disco.img arranque.img
qemu-system-i386 -drive file=arranque.img,format=raw,if=ide -serial stdio -m 32
```

Para una PC física, grabar `arranque.img` en un **pendrive dedicado** (`dd` borra todo el contenido) y arrancar en modo Legacy/BIOS/CSM, no UEFI. El sistema escribe su estado en el dispositivo de arranque. Limitaciones: solo BIOS, probado en QEMU y en una PC real (arranque desde pendrive).

### Uso: modo teclado (tk25)

Carpeta `teclado/sistema_teclado/`. Vos tecleás ejemplos (entradas y salida, 1 a 3 entradas) y el sistema busca la regla: la muestra, te deja probarla, se corrige con contraejemplos y recuerda reglas entre sesiones (hasta 6 aprendidas). Es el kernel v6.2 con `-D TECLADO=1`; con la bandera apagada la imagen es idéntica a v6.2.

```bash
cd teclado/sistema_teclado
python3 ensamblador.py kernel.asm disco_teclado.img -D TECLADO=1
cp disco_teclado.img ../../hardware_x86/ && cd ../../hardware_x86
./build.sh disco_teclado.img arranque_teclado.img
qemu-system-i386 -drive file=arranque_teclado.img,format=raw -m 32     # tecleás en la ventana
```

Probado en el simulador, en QEMU y en un PC real (arranque desde pendrive). Detalles, límites y pruebas: `teclado/sistema_teclado/README.md`. Un mismo `hardware_x86/` arranca todas las versiones (v6, v6.2, v3 y teclado).

### Uso: v7 (línea anterior)

```bash
gcc -O2 -o maquina maquina.c
cp v7/disco-o.img disco.img
./maquina disco.img --max-pasos 3000000000
# o con Python:  python3 emu.py disco.img
python3 ensam.py v7/kernel7t.asm disco_nuevo.img
```

### Estructura del ASM (`v7/kernel7t.asm`; v6 conserva el mismo esquema)

- **ISA (32 bits):** `[op:8][rd:4][rs:4][imm:16]`. 16 registros (`r0=0`, `r1..r7` uso libre de módulos, `r8..r15` reservados para el kernel, `lr=r14`, `sp=r15`).
- **Memoria (65536 palabras):**
  - `0x0000` (sector 0): cargador (`boot`).
  - `0x0100..0x3FFF` (sectores 1..63): código del kernel, `TESTS` y `MISIONES`.
  - `0x4000` (`VARS`): variables volátiles.
  - `0x4100` (`CH`): 8 canales (`c0..c7`; entrada desde `c0`, salida en `c7`).
  - `0x4200..0x43FF`: buffers de propuesta, respaldo (`BACKUP`) y mejor estado (`BESTC`).
  - `0x4400` (`PERS`): 1024 palabras persistentes.
  - `0xFF00..0xFF30`: E/S mapeada (`DISK_*`, `CON_OUT`, `POWER`, `CLOCK`).
- **Componentes:**
  - `verificar` + `autotest`: validación estática de módulos (escritura solo en `c1..c7`, sin tocar `r0`/`r8..r15`, saltos adelante o bucle único con cota `<= 15`, fin en `RET`; 22 casos al arranque).
  - `evaluar` / `validar_prueba`: aptitud en entrenamiento y validación en prueba separada.
  - `proponer` / `voraz_multi` / `buscar_pares`: cadenas, selectores, bucles acotados, combinación de biblioteca y búsqueda de pares.
  - `podar` / `biblioteca_guardar`: limpieza de slots sobrantes y almacenamiento de piezas.
  - `generar_mision`: síntesis de misiones nuevas tras completar o agotar las 21 fijas.
- **Novedades en v6:** biblioteca de piezas levantadas (`P_RLIB`), operadores `MAPRED` / `PARES` / `BUCLE` con estencilas, y descarte rápido de candidatos sin pérdida de resultados. En v6.2: el sistema también arma selectores `max`/`min` como segundo paso al inventar misiones.

### Límites conocidos

- Operadores, estencilas y semillas puestos a mano: el sistema aún no inventa operadores por sí solo.
- La biblioteca `P_RLIB` tiene 18 lugares y descarta piezas nuevas cuando se llena.
- Hardware: solo probado en QEMU; falta PC física, teclado y UEFI.
