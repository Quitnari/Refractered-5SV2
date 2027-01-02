#!/bin/bash
# Prueba el modo teclado sin escribir nada: le da ejemplos ya armados.
# Uso:  ./probar.sh            (muestra la lista)
#       ./probar.sh mayor      (corre una prueba)
cd "$(dirname "$0")"
[ ./maquina_k -nt maquina.c ] || gcc -O2 -o maquina_k maquina.c || exit 1
[ disco_teclado.img -nt kernel.asm ] || python3 ensamblador.py kernel.asm disco_teclado.img -D TECLADO=1 > /dev/null || exit 1   # tk73: arma lo que falte
caso="$1"
IMG=$(mktemp /tmp/disco_teclado_XXXXXX.img); trap 'rm -f "$IMG"' EXIT
cp disco_teclado.img "$IMG"      # se trabaja en una copia: el programa guarda su memoria en el disco
case "$caso" in
  # con menos de 9 ejemplos escritos, lo demas lo pregunta el (tk65): los Enter que siguen dicen que esta bien
  doble)   T=$'1\n1 2\n2 4\n3 6\n5 10\n\n\n\n\n7\n\n' ;;
  mayor)   T=$'2\n3 5 5\n9 2 9\n4 4 4\n1 7 7\n8 6 8\n\n\n\n\n\n6 11\n\n' ;;
  suma3)   T=$'3\n1 2 3 6\n2 2 2 6\n5 1 0 6\n4 4 4 12\n0 0 7 7\n3 0 1 4\n\n\n\n\n\n1 1 1\n\n' ;;   # con 6 o más ejemplos el sistema reserva 2 para comprobar (con 4 memorizaba)
  impar)   T=$'1\n3 1\n4 0\n7 1\n10 0\n5 1\n\n\n\n\n\n\n\n9\n\n' ;;
  menor)   T=$'2\n1 5 1\n6 2 0\n3 3 0\n0 9 1\n\n\n\n\n\n\n\n2 8\n\n' ;;
  corregir) T=$'2\n1 1 2\n2 2 4\n3 3 6\n\n3\n\n\n\n\n\n5 3\n\n' ;;   # primero cree que es el doble ; pregunta por 1 2, y lo corregimos (3)
  factorial) T=$'1\n1 1\n2 2\n3 6\n4 24\n5 120\n\n\n\n\n6\n\n' ;;   # un bucle: x! (hasta 15)
  sumatoria) T=$'1\n1 1\n2 3\n3 6\n4 10\n5 15\n\n\n\n\n6\n\n' ;;  # un bucle: 1+2+...+x (hasta 15)
  memoria) # sesion 1 ensena el cubo; sesion 2 (mismo disco) pide a^3+b^3, que sin memoria no se encuentra
     ./maquina_k "$IMG" --teclas $'1\n1 1\n2 8\n3 27\n4 64\n5 125\n6 216\n7 343\n8 512\n\n\n\n\n3\n\n\n' | sed -n '/Encontre/,$p'
     echo "----- segunda sesion: a^3 + b^3 -----"
     ./maquina_k "$IMG" --teclas $'2\n1 2 9\n2 3 35\n3 1 28\n0 4 64\n5 5 250\n2 2 16\n3 4 91\n1 1 2\n4 0 64\n2 5 133\n\n3 3\n\n\n' | sed -n '/== modo teclado/,$p'; exit 0 ;;
  metodos) # tk51: tres sesiones seguidas con reglas del mismo tipo (a*x + una constante grande, que se deduce de los datos):
     # en la tercera, el sistema prueba primero el metodo que le sirvio en las dos anteriores y la encuentra enseguida
     for t in $'1\n0 1234\n1 1271\n2 1308\n3 1345\n4 1382\n5 1419\n6 1456\n7 1493\n8 1530\n9 1567\n10 1604\n11 1641\n\n13\n\n\n' $'1\n0 999\n1 1052\n2 1105\n3 1158\n4 1211\n5 1264\n6 1317\n7 1370\n8 1423\n9 1476\n10 1529\n11 1582\n\n13\n\n\n' $'1\n0 4321\n1 4350\n2 4379\n3 4408\n4 4437\n5 4466\n6 4495\n7 4524\n8 4553\n9 4582\n10 4611\n11 4640\n\n13\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,/en resumen\|deducida/p'
     done; exit 0 ;;
  nombre) # tk66: "300 por dia y 5 por kilometro" queda guardada con el nombre "alquiler" ; en otro arranque alcanza con escribir el nombre (= 2300 para 6 100), y avisa si una entrada cae fuera de lo que vio
     for t in $'2\n2 150 1350\n5 420 3600\n3 80 1300\n7 610 5150\n4 260 2500\n\n\n\n\n\nalquiler\n' $'alquiler\n6 100\n2 9000\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Se hacer\|^Encontre/,$p'
     done; exit 0 ;;
  corrige) # tk66: "9 por viaje" se guarda con nombre ; usandola, 77 da 693 y era 400 (hasta 400 por mes): "no", 400 (tk68: lo de antes sigue igual, Enter), y aprende el tope (= 400 para 50 y = 396 para 44) ; en otro arranque ya lo sabe (= 180, = 400, = 400)
     for t in $'1\n12 108\n30 270\n5 45\n21 189\n38 342\n\n\n\n\n\n\nviajes\n' $'viajes\n20\n77\nno\n400\n\n400\n\n\n\n\n\n\n50\n44\n\n' $'viajes\n20\n90\n45\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Se hacer\|^Encontre/,$p'
     done; exit 0 ;;
  robot) # tk69: un robot en un pasillo inventado (el 7: avanza 10 por cada fuerza, menos 33, y no lo sabe): prueba, aprende, y llega a las marcas ; en la sexta le cambian el piso sin avisarle (14 por cada fuerza), se da cuenta, y aprende de nuevo
      ./maquina_k "$IMG" --teclas $'robot\n7\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  robot2) # tk69: lo mismo, con fuerza y tiempo (el 8)
      ./maquina_k "$IMG" --teclas $'robot\n8\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  robot3) # tk70: lo mismo, pero nada le sale justo: la misma fuerza un dia avanza 47 y otro 49 (desde el 100, los mundos inventados miden con error)
      ./maquina_k "$IMG" --teclas $'robot\n107\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  robot4) # tk71: un robot con dos motores, en un cuarto (desde el 200): aprende a girar para los dos lados y a ir derecho, cada cosa cuando le hace falta ; despues va a 12 marcas, y en el medio le cambian una rueda sin avisar
      ./maquina_k "$IMG" --teclas $'robot\n205\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  cuarto) # tk71: lo mismo, con un cuerpo de verdad: el robot dice que fuerza le da a cada motor ("> 20 23 : ") y le contestan cuanto avanzo y cuanto giro ; la marca se la dicen una sola vez ; en la tercera meta, la rueda derecha anda menos
      ./maquina_k "$IMG" --teclas $'robot\n\n3\n60\n120 60\n3 8\n17 51\n33 98\n52 155\n72 216\n42 126\n40 121\n0 0\n3 8\n0 0\n15 45\n33 98\n55 165\n79 236\n46 139\n45 136\n0 0\n66 199\n21 64\n0 0\n123 1\n71 214\n83 359\n66 198\n57 359\n90 300\n22 67\n71 358\n150 200\n43 129\n40 121\n57 170\n24 73\n45 136\n44 132\n8 23\n38 113\n61 356\n58 0\n0 0\n13 39\n13 359\n100 45\n16 47\n83 357\n\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  lista) # tk72: cosas que se hacen con una lista de numeros.  "horas extra" (lo que pasa de 8, sumado: = 6 para 10 9 8 4 11) ; "promedio" (redondeado), con un ejemplo mal escrito (84 por 8): se da cuenta, y pregunta por ese ; en otro arranque, las horas extra son desde 6: "no", 7, y la aprende de nuevo (= 9 para 9 10 8)
     for t in $'horas extra\nlista\n9 8 10 7 3\n8 8 12 4\n10 11 6 8 9 6\n7 5 8 0\n8 13 9 4 10 8\n\n\n\n\n10 9 8 4 11\n\n\n' $'promedio\nlista\n7 8 9 6 8\n10 9 4 8\n5 6 6 7 6\n9 8 8 84\n3 7 6 5\n2 10 6 5 6\n\n7\n6\n\n\n\n\n7 8 8 10\n\n\n' $'horas extra\n9 10 8\n12 7\nno\n7\n10\n10\n14\n\n\n\n9 10 8\n\n\n'; do
       echo "----- arranque -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Cuantas entradas\|^Se hacer/,$p'
     done; exit 0 ;;
  condicion) # tk73: "si el total pasa de 100, 10% menos" con 5 ejemplos: encuentra los dos casos, pregunta justo en el corte (100: queda igual) y la guarda (= 99 para 60 50 y = 100 para 50 50) ; en otro arranque el descuento es 20%: "no", 112, y la aprende de nuevo (= 160 para 100 100)
     for t in $'compra\nlista\n30 25 55\n80 50 117\n12 40 33 85\n70 45 20 15 135\n60 20 10 90\n\n117\n136\n107\n100\n\n\n\n\n\n\n60 50\n50 50\n\n\n' $'compra\n60 80\nno\n112\n55\n85\n120\n90\n104\n81\n151\n\n\n\n\n100 100\n\n\n'; do
       echo "----- arranque -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Cuantas entradas\|^Se hacer/,$p'
     done; exit 0 ;;
  viatico) # tk74: dos cuentas, cada una con su numero: "35 por dia y 3 por kilometro" (= 645 para 100 60 20) ; y "me quedan 200 menos el triple": antes de quedarse con la regla pregunta por una lista que da menos que 0 (0), y la aprende con ese piso (= 0 para 40 50, = 140 para 10 10)
     for t in $'viatico\nlista\n30 25 235\n80 50 40 615\n12 71\n70 45 20 15 590\n60 20 310\n\n\n\n\n100 60 20\n\n\n' $'me queda\nlista\n10 25 95\n8 5 14 119\n30 110\n12 3 20 6 77\n16 2 146\n\n\n\n\n0\n\n40 50\n10 10\n\n\n'; do
       echo "----- arranque -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Cuantas entradas\|^Se hacer/,$p'
     done; exit 0 ;;
  recuerda) # tk74: un robot en un pasillo donde lo que hizo antes cuenta, y no lo sabe (302: si la vez anterior empujo con 30 o mas, patina, y avanza 20 menos): lo descubre, pide descansar cuando no le entra otra, y llega ; en la sexta meta cambia el piso ; y el 409: arrastra la mitad de lo que avanzo antes, y ademas mide con error
     for t in $'robot\n302\n\n\n' $'robot\n409\n\n\n'; do
       echo "----- arranque -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Cuantas entradas\|^Se hacer/,$p'
     done; exit 0 ;;
  vela) # tk70: una persona que mide: una vela que se gasta 7 por hora, medida con una regla que le erra hasta 3 ; un numero lo anoto mal (129), y el se lo hace medir de nuevo ; en otro arranque la usa
     for t in $'vela\n1\n5 206\n9 175\n14 144\n20 98\n28 45\n\ns\n221\n129\n70\n122\n\n\n\n\n\n' $'vela\n12\n25\n\n\n'; do
       echo "----- arranque -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Cuantas entradas\|^Se hacer/,$p'
     done; exit 0 ;;
  cuerpo) # tk69: el mundo es de verdad: el robot dice que hace ("> 12 : ") y le contestan cuanto avanzo (aca, 5 por cada fuerza, menos 8 ; y desde la cuarta meta, 7) ; las metas tambien se las dan
      ./maquina_k "$IMG" --teclas $'robot\n\n1\n60\n27\n82\n142\n217\n292\n12\n252\n177\n100\n102\n2\n37\n37\n200\n202\n2\n90\n132\n118\n55\n153\n27\n146\n111\n104\n34\n150\n153\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  grande) # tk68: escribe "total = alquiler + luz" con el disco vacio: le faltan las dos, se las ensenan ahi mismo, y sigue (= 1845 para 3 40 100 y = 2660 para 6 100 45)
      ./maquina_k "$IMG" --teclas $'total = alquiler + luz\n2\n7 95 2575\n4 52 1460\n7 157 2885\n5 151 2255\n5 108 2040\n\n\n\n\n\n1\n67 514\n22 199\n150 1095\n135 990\n124 913\n\n\n\n\n\n3 40 100\n6 100 45\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  cambio) # tk68: aprende "luz" (7 por a, mas 45), y sin apagar la usa: ahora sale 9 por a ; pregunta si lo de antes sigue igual, y la aprende de nuevo (= 745 para 100, y despues = 1845 para 200)
      ./maquina_k "$IMG" --teclas $'luz\n1\n67 514\n22 199\n150 1095\n135 990\n124 913\n\n\n\n\n\nluz\n100\nno\n945\n1161\n1062\n\n\n\n\n200\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  armar) # tk68: sabe "alquiler" y le dan ejemplos de 4 entradas: se da cuenta de que es alquiler(a, b) + c*d, y queda como "mes" (= 1200 para 3 40 5 20)
      ./maquina_k "$IMG" --teclas $'alquiler\n2\n7 95 2575\n4 52 1460\n7 157 2885\n5 151 2255\n5 108 2040\n\n\n\n\n\n4\n1 83 5 69 1060\n6 181 4 68 2977\n10 137 1 75 3760\n7 157 12 89 3953\n9 121 13 32 3721\n1 37 4 58 717\n\n\n\n\nmes\n3 40 5 20\n\n\n' | sed -n '/^Cuantas entradas/,$p'; exit 0 ;;
  forma) # tk67: "HHMM mas 100 minutos" con 5 ejemplos.  Ya conoce la forma: cambia los numeros y sale en el momento (tk66 pedia 7 ejemplos mas antes de encontrarla); primero prueba una casual, y el mismo la descarta preguntando (= 1720 para 1540 y = 915 para 735)
      ./maquina_k "$IMG" --teclas $'1\n915 1055\n1130 1310\n1405 1545\n1720 1900\n2050 2230\n\n1202\n\n\n\n\n1540\n\n735\n\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  distancia) # tk66: la distancia entre dos numeros, con 5 ejemplos que tienen todos el primero mas grande: da "a - b", y ahi no se sabe si es eso o la distancia: pregunta al reves (8 52: 44), y le sale (= 35 para 10 45 y para 45 10)
      ./maquina_k "$IMG" --teclas $'2\n15 4 11\n60 52 8\n75 23 52\n38 23 15\n77 35 42\n\n\n44\n\n\n\n10 45\n\n45 10\n\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  pocos) # tk65: "300 por dia y 5 por kilometro" con 5 ejemplos: lo demas lo pregunta el, y alcanza con Enter (= 2300 para 6 100)
      ./maquina_k "$IMG" --teclas $'2\n2 150 1350\n5 420 3600\n3 80 1300\n7 610 5150\n4 260 2500\n\n\n\n\n6 100\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  charla) # tk65 (tk67: otras preguntas): "50 mas 8 cada 100 metros empezados" con 5 ejemplos: pregunta por un multiplo justo (1000: 130, y le daba 138), y acierta los demas (= 154 para 1300 y = 162 para 1301)
      ./maquina_k "$IMG" --teclas $'1\n735 114\n1772 194\n2885 282\n1212 154\n944 130\n\n130\n\n\n\n\n1300\n\n1301\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  malescrito) # tk64: "50 mas 8 cada 100 metros empezados", con un ejemplo mal escrito (2022 228, y era 218): primero pregunta si los numeros pueden errar (tk70 ; Enter = son justos), y dice cual es ; escrito bien, encuentra la regla (= 154 para 1300 y = 162 para 1301)
      ./maquina_k "$IMG" --teclas $'1\n735 114\n1772 194\n2885 282\n2660 266\n1212 154\n2022 228\n944 130\n2004 218\n1200 146\n811 122\n2128 226\n2220 234\n1026 138\n73 58\n\n\n2022 218\n1300\n\n1301\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  hasta) # tk64: "a personas en autos de b lugares, a c cada auto, hasta 900" (= 650 para 100 8 50 y = 900 para 140 4 60): un tope sobre una cuenta de varios pasos
      ./maquina_k "$IMG" --teclas $'3\n6 5 74 148\n13 4 49 196\n34 8 25 125\n60 8 72 576\n83 6 24 336\n47 7 83 581\n93 3 67 900\n7 4 31 62\n20 3 78 546\n25 7 63 252\n56 6 39 390\n28 8 24 96\n104 4 46 900\n48 4 88 900\n75 7 86 900\n85 5 62 900\n\n100 8 50\n\n140 4 60\n\n\n' | sed -n '/Buscando/,$p'; exit 0 ;;
  practica) # tk63: "un numero de 3 cifras al reves, en docenas y sueltos" no le sale: queda pendiente y prueba todo lo que sabe (medio minuto) ; despues aprende "3 cifras al reves" (= 714 para 417), practica solo con lo pendiente y le sale ; con 0 lo muestra (= 5906 para 417)
     for t in $'1\n555 4603\n554 3711\n401 808\n359 7905\n595 4907\n775 4801\n189 8109\n495 4906\n867 6400\n180 609\n177 6403\n307 5807\n397 6601\n175 4707\n\n\n' $'1\n946 649\n743 347\n414 414\n962 269\n864 468\n725 527\n161 161\n327 723\n777 777\n965 569\n992 299\n231 132\n\n417\n\n\n' $'0\n417\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Tengo/p;/Buscando\| - un problema/,$p'
     done; exit 0 ;;
  metodo) # tk62: arma su propia manera de mirar los datos: minutos a HHMM (= 1640 para 1000); con ese metodo, 200 por hora y 3 por minuto (= 830 para 250); segundos a HHMMSS (= 24640 para 10000); y con esos como piezas, la suma de tres tiempos (= 24640 para 3000 4000 3000)
     for t in $'1\n357 557\n876 1436\n1320 2200\n596 956\n1001 1641\n462 742\n992 1632\n1069 1749\n395 635\n1054 1734\n1100 1820\n503 823\n\n1000\n\n\n' $'1\n81 263\n134 442\n22 66\n323 1069\n238 774\n104 332\n369 1227\n71 233\n388 1284\n343 1129\n186 618\n50 150\n\n250\n\n\n' $'1\n9599 23959\n2837 4717\n659 1059\n10151 24911\n13985 35305\n12525 32845\n11833 31713\n4369 11249\n6391 14631\n8861 22741\n14667 40427\n561 921\n\n10000\n\n\n' $'3\n3236 4874 1595 24145\n1888 1470 1690 12408\n1487 851 1339 10117\n2421 204 3715 14540\n3931 1046 330 12827\n4334 1481 4124 24539\n3738 2595 4194 25527\n797 2180 1391 11248\n2777 2601 710 14128\n4540 3106 372 21338\n1850 2690 2876 20336\n670 2645 893 11008\n\n3000 4000 3000\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Tengo/p;/Buscando/,$p'
     done; exit 0 ;;
  cadena) # tk61: aprende un impuesto por tramos (= 300 para 1500), con eso "lo que queda del sueldo" (= 1206 para 1507), y con eso "por b sueldos" (= 3618 para 1507 3)
     for t in $'1\n530 53\n1180 236\n1290 258\n1360 272\n1230 246\n1070 214\n710 71\n740 74\n1340 268\n720 72\n770 77\n1330 266\n\n1500\n\n\n' $'1\n674 607\n824 742\n1274 1020\n1429 1144\n1324 1060\n513 462\n876 789\n1026 821\n901 811\n1596 1277\n871 784\n503 453\n507 457\n\n1507\n\n\n' $'2\n1348 20 21580\n1151 2 1842\n792 3 2139\n711 7 4480\n1166 24 22392\n1427 21 23982\n1583 19 24073\n1014 5 4060\n1076 23 19803\n467 9 3789\n1233 11 10857\n1452 6 6972\n780 5 3510\n\n1507 3\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  orden) # tk60: aprende las horas extra (horas, precio) y las reconoce en (precio, horas) (= 1650 para 30 50) y adentro de (c, horas, precio) menos c% (= 1320 para 20 50 30)
     for t in $'2\n56 30 1920\n22 14 308\n47 76 3838\n50 72 3960\n60 51 3570\n20 19 380\n33 41 1353\n49 56 2996\n51 15 847\n37 63 2331\n40 27 1080\n45 87 4132\n\n50 30\n\n\n' $'2\n69 51 3898\n84 47 4242\n42 58 2814\n58 31 1798\n23 39 897\n83 65 6432\n21 19 399\n35 39 1365\n39 43 1735\n47 21 987\n18 38 684\n67 57 4388\n49 41 2033\n\n30 50\n\n\n' $'3\n13 27 55 1292\n15 42 49 1791\n11 59 12 732\n5 45 25 1128\n4 20 81 1556\n32 44 14 438\n8 59 76 4790\n26 47 86 3214\n29 48 45 1662\n29 59 46 2238\n34 26 43 738\n24 22 65 1087\n17 51 65 3048\n\n20 50 30\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  muchas) # tk59: ensena 6 reglas largas seguidas (en tk58 entraban unas 4) y vuelve a la primera (horas extra) con otros ejemplos: la reconoce (= 1650 para 50 30)
     for t in $'2\n56 30 1920\n22 14 308\n47 76 3838\n50 72 3960\n60 51 3570\n20 19 380\n33 41 1353\n49 56 2996\n51 15 847\n37 63 2331\n40 27 1080\n45 87 4132\n\n50 30\n\n\n' $'2\n535 44 300\n325 54 150\n723 32 492\n591 47 314\n732 58 308\n408 41 241\n196 17 163\n440 38 273\n61 3 60\n433 45 239\n544 42 316\n330 12 291\n\n300 25\n\n\n' $'2\n21 37 777\n23 16 418\n16 33 528\n19 19 411\n26 10 310\n9 23 257\n32 14 498\n12 36 482\n25 31 775\n28 29 812\n10 10 150\n34 18 612\n7 36 302\n22 14 358\n\n5 20\n\n\n' $'1\n27 80\n2 35\n67 152\n95 203\n5 41\n21 69\n31 87\n3 37\n8 46\n88 190\n19 66\n89 192\n\n7\n\n\n' $'1\n16 100\n20 100\n27 100\n14 100\n18 100\n12 100\n63 199\n56 178\n81 253\n49 157\n53 169\n48 154\n\n12\n\n\n' $'2\n18 58 812\n15 62 775\n11 42 441\n7 74 518\n6 50 300\n4 60 240\n13 26 299\n10 80 800\n19 16 232\n3 26 78\n2 34 68\n12 28 308\n\n5 30\n\n\n' $'2\n44 24 1104\n58 75 5025\n35 20 700\n46 29 1421\n50 66 3630\n37 11 407\n54 77 4697\n24 64 1536\n57 85 5567\n40 39 1560\n43 45 2002\n21 46 966\n\n50 30\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  pieza) # tk58: aprende las horas extra (= 1650 para 50 30) y despues las usa para "horas extra menos c% de aportes" (= 1320 para 50 30 20)
     for t in $'2\n12 30 360\n48 25 1300\n35 18 630\n55 40 2500\n20 55 1100\n60 12 840\n38 70 2660\n44 33 1518\n8 90 720\n52 21 1218\n27 45 1215\n70 16 1360\n33 62 2046\n65 50 3875\n\n50 30\n\n\n' $'3\n10 20 5 190\n44 31 12 1255\n22 57 30 878\n51 18 8 936\n37 44 20 1303\n66 29 17 1902\n29 73 25 1588\n59 36 10 2220\n15 11 40 99\n47 62 3 3038\n41 80 15 2822\n25 35 33 587\n\n50 30 20\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  tarifa) # tk57: horas extra al 50% desde 40 (= 1200 para 40 30 y 1650 para 50 30) y "desde 10 unidades, a mitad de precio" (= 400 para 30 20)
     for t in $'2\n12 30 360\n48 25 1300\n35 18 630\n55 40 2500\n20 55 1100\n60 12 840\n38 70 2660\n44 33 1518\n8 90 720\n52 21 1218\n27 45 1215\n70 16 1360\n33 62 2046\n65 50 3875\n\n40 30\n\n50 30\n\n\n' $'2\n3 30 90\n12 25 275\n5 18 90\n14 40 480\n7 55 385\n10 12 120\n2 70 140\n16 33 429\n6 90 540\n11 21 220\n8 45 360\n18 17 238\n4 62 248\n9 51 459\n\n30 20\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  tramos) # tk56: "si a > 100, a con b% de descuento; si no, a" (pide 99, 100 y 101 para asegurar el corte) y "envio gratis desde 500"
     for t in $'2\n30 20 30\n45 10 45\n60 35 60\n72 8 72\n85 50 85\n98 15 98\n120 15 102\n150 40 90\n210 12 185\n260 25 195\n340 18 279\n430 22 336\n615 5 585\n900 40 540\n\n99 20\n\n100 20\n100\n101 20\n\n500 30\n\n\n' $'2\n2 30 110\n3 45 185\n5 60 350\n7 22 204\n4 80 370\n9 38 392\n12 15 230\n14 70 980\n16 33 528\n11 90 990\n20 41 820\n25 64 1600\n18 27 536\n30 55 1650\n\n40 60\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  porcentaje) # tk55: el 15% de a (= 150 para 1000) y "a con b% de descuento" (= 225 para 300 25; tk54 no la encontraba)
     for t in $'1\n30 4\n85 12\n140 21\n215 32\n270 40\n360 54\n455 68\n520 78\n600 90\n710 106\n880 132\n975 146\n\n1000\n\n\n' $'2\n120 15 102\n250 10 225\n80 35 52\n430 22 336\n615 5 585\n900 40 540\n340 18 279\n75 60 30\n510 27 373\n205 12 181\n760 33 510\n990 8 911\n\n300 25\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  cortes) # tk54: 1000-3a (tk53 daba (989*a + 8) mod 992) y "si a < 40: a+7, si no 3a"; pide 39 y 40 para asegurar el corte
     for t in $'1\n3 991\n8 976\n14 958\n21 937\n27 919\n36 892\n45 865\n52 844\n60 820\n71 787\n88 736\n97 709\n\n0\n\n\n' $'1\n3 10\n8 15\n14 21\n21 28\n27 34\n36 43\n45 135\n52 156\n60 180\n71 213\n88 264\n97 291\n\n39\n\n40\n\n300\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  larga) # tk53: sesion 1 ensena 4a+7b+2c+90 (3 entradas; tk52 no la podia guardar); sesion 2, la misma con otros ejemplos: la reconoce
     for t in $'3\n5 2 9 142\n1 11 4 179\n8 0 6 134\n3 7 13 177\n12 5 1 175\n0 9 8 169\n7 3 2 143\n10 14 5 238\n2 6 11 162\n14 1 0 153\n6 12 7 212\n4 8 3 168\n\n4 11 6\n\n\n' $'3\n6 3 10 155\n2 13 1 191\n9 4 0 154\n0 5 12 149\n11 8 6 202\n15 2 3 170\n3 10 14 200\n7 7 9 185\n1 0 5 104\n13 6 2 188\n8 15 4 235\n5 9 11 195\n\n4 11 6\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  vida) # tk75: un robot que vive solo, para mirar: no sabe que hace cada boton, ni que es cada cosa.  Sigue donde quedo la vez pasada (vida.img).  ./probar.sh vida 12 : otro mundo ; desde el 100, con motores (./probar.sh vida 107) ; desde el 200, sin decirle donde esta (./probar.sh vida 210)
     [ "$(tput cols 2>/dev/null || echo 80)" -ge 80 ] && [ "$(tput lines 2>/dev/null || echo 25)" -ge 25 ] || { echo "Agranda la ventana (80 columnas por 25 renglones) y proba de nuevo."; exit 1; }
     if [ ! -f vida.img ]; then cp disco_teclado.img vida.img
     elif [ disco_teclado.img -nt vida.img ]; then cp disco_teclado.img "$IMG"; dd if=vida.img of="$IMG" bs=1024 skip=300 seek=300 count=20 conv=notrunc status=none; cp "$IMG" vida.img; fi     # programa nuevo, la misma vida
     ./maquina_k vida.img --empezar "$(printf 'vida\n%s\n.' "${2:-7}")" --max-pasos 2000000000; exit 0 ;;
  vidas) # tk75: lo mismo, sin esperar: como esta despues de 60, de 400 y de 1500 botones (con el mismo disco)
     for n in 60 400 1500; do echo "----- $n botones -----"; ./maquina_k "$IMG" --teclas "$(printf 'vida\n7 %s\n.' $n)" | tr -d '\033' | sed 's/\[[0-9;]*[mH]//g' | sed -n '/UN ROBOT QUE VIVE/,/^Enter/p'; done; exit 0 ;;
  motores) # tk76: un cuerpo con motores (mundo 107): despues de 17, de 60, de 400 y de 1500 botones ; y otro dia, sigue
     for n in 17 60 400 1500; do echo "----- $n botones -----"; ./maquina_k "$IMG" --teclas "$(printf 'vida\n107 %s\n.' $n)" | tr -d '\033' | sed 's/\[[0-9;]*[mH]//g' | sed -n '/UN ROBOT QUE VIVE/,/^Enter/p'; done; exit 0 ;;
  ubica) # tk77: nadie le dice donde esta (mundo 210): despues de 40, de 300 y de 1500 botones ; verde: donde esta ; rosa: donde cree ; y otro dia, sigue
     for n in 40 300 1500; do echo "----- $n botones -----"; ./maquina_k "$IMG" --teclas "$(printf 'vida\n210 %s\n.' $n)" | tr -d '\033' | sed 's/\[[0-9;]*[mH]//g' | sed -n '/UN ROBOT QUE VIVE/,/^Enter/p'; done; exit 0 ;;
  pisos) # tk75: tres sesiones, cada cosa hecha sobre la anterior: semana (a div 7), precio (11 por semana, mas 15), resto (lo que sobra de precio al partirlo en 90) ; la tercera, sola, no la encuentra
     for t in $'1\n924 132\n1198 171\n895 127\n931 133\n86 12\n1493 213\n1053 150\n1380 197\n1374 196\n969 138\n1378 196\n1392 198\n1418 202\n708 101\n\n\nsemana\n' $'1\n759 1203\n949 1500\n798 1269\n410 653\n609 972\n109 180\n857 1357\n487 774\n577 917\n618 983\n898 1423\n1003 1588\n474 752\n171 279\n\n\nprecio\n' $'1\n518 19\n668 70\n405 12\n493 65\n396 1\n236 18\n599 50\n976 14\n1143 8\n1253 4\n488 54\n298 27\n1139 87\n1292 59\n\n\nresto\n' $'resto\n100\n1000\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/^Encontre\|^resto:/,$p'
     done; exit 0 ;;
  modulo) # tk52: sesion 1 ensena a mod 23 (tk51 no la podia guardar); sesion 2, la misma con otros ejemplos: la reconoce
     for t in $'1\n3 3\n8 8\n14 14\n21 21\n27 4\n36 13\n45 22\n52 6\n60 14\n71 2\n\n57\n\n\n' $'1\n5 5\n11 11\n19 19\n24 1\n33 10\n40 17\n49 3\n58 12\n66 20\n75 6\n\n57\n\n\n'; do
       echo "----- sesion -----"; ./maquina_k "$IMG" --teclas "$t" | sed -n '/Buscando/,$p'
     done; exit 0 ;;
  reconoce) # tk50: sesion 1 ensena 3a+7; sesion 2 (mismo disco) la misma regla con otros ejemplos: la reconoce de la memoria y no la busca
     ./maquina_k "$IMG" --teclas $'1\n0 7\n1 10\n2 13\n3 16\n4 19\n5 22\n6 25\n7 28\n\n\n\n\n\n\n9\n\n\n' | sed -n '/Encontre/,$p'
     echo "----- segunda sesion: la misma regla con otros ejemplos -----"
     ./maquina_k "$IMG" --teclas $'1\n10 37\n11 40\n12 43\n13 46\n14 49\n15 52\n16 55\n17 58\n\n\n20\n\n\n' | sed -n '/== modo teclado/,$p'; exit 0 ;;
  *) echo "Pruebas disponibles: doble mayor suma3 impar menor corregir factorial sumatoria memoria reconoce metodos modulo larga cortes porcentaje tramos tarifa pieza muchas orden cadena metodo practica malescrito hasta pocos charla nombre corrige distancia forma robot robot2 robot3 robot4 cuerpo cuarto lista condicion viatico recuerda vida vidas motores ubica pisos vela grande cambio armar"; echo "Ejemplo:  ./probar.sh mayor"; exit 0 ;;
esac
./maquina_k "$IMG" --teclas "$T" | sed -n '/== modo teclado/,$p'
