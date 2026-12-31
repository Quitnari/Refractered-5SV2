; =====================================================================
;  KERNEL del sistema autónomo.  Todo lo que sigue corre DENTRO de la máquina.
;
;  Qué hace:
;   1. Arranca desde el disco (sector 0 = cargador, sectores 1.. = kernel).
;   2. Se autoevalúa: prueba su propio VERIFICADOR contra módulos maliciosos.
;   3. Recupera su memoria del disco (o nace de cero).
;   4. Cumple MISIONES: cada misión es una tabla de ejemplos (x -> y) que el
;      sistema no conoce como fórmula; debe descubrir una cadena de módulos
;      que la reproduzca.
;   5. Mejora solo: un PROPONENTE inventa o retoca módulos, el VERIFICADOR
;      decide si se pueden ejecutar, el EVALUADOR mide el resultado y el
;      SELECTOR conserva o revierte. Además aprende qué tipos de retoque
;      funcionan mejor (pesos persistentes).
;   6. Guarda todo en disco para seguir en el próximo arranque.
;
;  SEGURIDAD (sin hardware que ayude): un módulo generado solo se ejecuta si el
;  VERIFICADOR demuestra, mirando sus instrucciones, que:
;     - solo escribe en los canales de datos (direcciones constantes),
;     - solo lee los canales, y no toca registros del kernel (r0, r8..r15),
;     - solo salta hacia adelante (termina siempre), no llama a nada,
;     - termina en RET.
;  Si no lo demuestra, no se instala.
;
;  Convención: toda rutina puede pisar r1..r13 salvo que se diga lo contrario;
;  los datos que deben sobrevivir a una llamada se guardan en memoria.
;  Los módulos generados solo pueden tocar r1..r7: r8 sobrevive a su ejecución.
; =====================================================================

.equ CLOCK,     0xFF30           ; instrucciones ejecutadas en este arranque (lo cuenta la máquina)
.equ DISK_CMD,  0xFF00
.equ DISK_SEC,  0xFF01
.equ DISK_ADDR, 0xFF02
.equ CON_OUT,   0xFF10
.equ POWER,     0xFF20

; ---- parámetros ajustables
.equ NSLOT,         8            ; módulos simultáneos en la cadena
.equ NKIND,         15           ; tipos de retoque (11 biblioteca, 12 combinar, 13 selector nuevo, 14 retocar selector)
.equ TECLADO,         0            ; 1 = (con MODO=0) una persona da los ejemplos por teclado; el sistema busca la regla
.if TECLADO
.empaquetar                     ; tk50: en el modo teclado cada .str va de a 4 letras por palabra (puts las desarma)
.endif
.if TECLADO
.equ BUCLE_M,         15           ; cota de los bucles que arma el buscador (el verificador acepta hasta 15)
.else
.equ BUCLE_M,         7
.endif
.equ MODO,            0            ; 0 = acertijos y misiones inventadas;  1 = MISIONES INTERACTIVAS por turnos (usar con -D NMIS=2 -D MAX_GEN=0)
.ifnot MODO
.equ INTMIS, 0
.equ evaluar_int, 0
.equ buscar_memoria2, 0
.equ generar_int, 0
.equ CELLK, 0
.equ CELLF, 0
.equ buscar_capa, 0
.equ cache_guardar, 0
.equ imprimir_cmod, 0
.equ imprimir_cond, 0
.equ imprimir_celdas, 0
.endif
.equ EINT,            48           ; palabras por misión interactiva
.equ PISTA_BOTON,      1            ; 1: c0 = 2 sobre el botón (pista de la acción); 0: sin pista
.equ FORZAR_CELDA,     255          ; (pruebas) 0..NCELL-1 = todas las misiones inventadas son de esa celda
.equ FORZAR_TIPO,      0            ; (pruebas) 1..4 = fuerza el tipo de entorno inventado en modo interactivo
.equ MAX_GEN,         1000         ; misiones que el sistema inventa por su cuenta después de las fijas (0 = ninguna)
.equ LIM_PASOS,        1800000000   ; el kernel guarda y se apaga solo al llegar a este cómputo (la máquina corta a los 2.000 millones)
.equ LIM_CADENA,       1200000000   ; modo interactivo: una cadena de misiones resueltas al instante se corta acá (deja margen para una búsqueda más)
.equ PESO_MAX,         20           ; tope del peso de un tipo de retoque (evita que uno monopolice)
.equ SEC2,            0x5000       ; 132 segundos pasos ya verificados (8 palabras cada uno)
.if TECLADO
.equ NSEG,            288          ; (modo teclado: 24 operandos = 7 canales + constantes 0..15 + c7)
.else
.equ NSEG,            132
.endif
.if TECLADO
.equ SEC3,            0x5A00       ; (modo teclado: SEC2 ocupa 288 x 8 = 0x900 palabras desde 0x5000)
.else
.equ SEC3,            0x5600       ; selectores max/min(c7, entrada) como segundos pasos (16 palabras cada uno)
.endif
.equ NSEL,            6            ; 3 entradas x 2 orientaciones
.if TECLADO
.equ NSEGT,           294          ; NSEG + NSEL
.else
.equ NSEGT,           138          ; NSEG + NSEL
.endif
.equ V_PNC,           VARS+228     ; palabras del segundo paso que se prueba
.equ PRESUP_GEN,      3000         ; ciclos máximos por misión inventada
.equ NTOT,            NMIS+MAX_GEN
.equ PRESUPUESTO,     6000         ; ciclos máximos por acertijo; si se agotan queda pendiente y se sigue con el siguiente
.equ MIS_VORAZ,      8            ; desde esta misión (los acertijos) se usa la reconstrucción voraz
.equ NMIS,          21           ; misiones y acertijos definidos
.equ MIS_INICIO,    0            ; por cuál empieza un sistema nuevo (8 = directo a los acertijos de arreglos)
.equ PLANTILLAS,       1            ; 1 = la construcción voraz también prueba acumuladores y bucles filtrados
.equ GREEDY_TRIES,   5            ; intentos voraces por reconstrucción (se queda el mejor)
.equ GREEDY_REINICIO, 1           ; 1 = tras un reinicio por estancamiento en una misión de VARIAS entradas se reconstruye de forma voraz
.equ GREEDY_INICIO,  1            ; 1 = al empezar una misión de VARIAS entradas se prueba la reconstrucción voraz desde cero
.equ ME,            192          ; palabras por misión en la tabla          ; palabras por misión en la tabla
.equ MAX_CICLOS,    40000        ; ciclos por arranque
.equ GUARDAR_CADA,  250
.equ LIM_ESTANCADO, 2500
.equ RET_EVERY,    250           ; cada cuántos ciclos sin récord se vuelve al mejor estado
.equ PESO_MIN,     3             ; piso de los pesos de los operadores tras normalizar
.equ GATE12,       0             ; el retoque "combinar-piezas" solo se prueba tras tantos ciclos sin récord
.equ HOT,          8             ; temperatura del recocido: prob. de aceptar un empeoramiento d = 1/(1+d*d/HOT)
.equ KSECT,         64           ; el cargador lee los sectores 1..KSECT-1 (código del kernel: hasta 16384 palabras)
.equ SAVE_SEC,      128          ; primer sector de disco donde se guarda la memoria
.equ PERS_SECT,     4            ; cuántos sectores ocupa la memoria persistente (1024 palabras)
.if MODO
.equ MAGIC,         0x53595340
.else
.equ MAGIC,         0x53595341            ; MODO=0 con levantamiento: cambia el formato de PERS (P_RLIB), un disco v3 no se reanuda
.endif
.equ PODAR,         1            ; 1 = al cumplir una misión, quitar los módulos que sobran
.equ LIB_N,         16           ; piezas que caben en la biblioteca
.equ LIB_ENT,       18           ; palabras por pieza: [puntaje, nº instrucciones, 16 palabras]
.equ SEED0,         2463534242

; ---- mapa de memoria
.equ VARS,      0x4000           ; variables volátiles (todo lo que está arriba de 0x4000 son datos)
.equ CH,        0x4100           ; 8 canales de datos (c0 = entrada, c7 = salida)
.equ PRO_N,     0x4200           ; propuesta: nº de instrucciones
.equ PRO_W,     0x4201           ; propuesta: palabras
.equ BACKUP,    0x4220           ; copia de seguridad del sector que se retoca
.equ PRO2_N,     0x4240           ; segunda propuesta (para retoques dobles)
.equ PRO2_W,     0x4241
.equ BACKUP2,    0x4260
.equ BESTC,     0x4300           ; copia del MEJOR estado conocido (160 palabras)
.equ PERS,      0x4400           ; ---- memoria persistente (1024 palabras = 4 sectores de disco)
.equ P_MAGIC,   PERS+0
.equ P_CICLO,   PERS+1
.equ P_SEED,    PERS+2
.equ P_MIS,     PERS+3
.equ P_BEST,    PERS+4
.equ P_RESUELTAS, PERS+5
.equ P_ACEPT,   PERS+6
.equ P_RECH,    PERS+7
.equ P_SINMEJ,  PERS+8
.equ P_ARRANQUES, PERS+9
.equ P_NIVEL,   PERS+14          ; dificultad actual de las misiones inventadas (1..3)
.equ P_RACHA,   PERS+15          ; aciertos seguidos en ese nivel
.equ P_GTRY,    PERS+244         ; misiones inventadas intentadas, por nivel
.equ P_PARES,   PERS+252         ; búsquedas exhaustivas de pares que encontraron solución
.equ P_PARTRY,  PERS+253         ; ... y las que se intentaron
.equ P_GOK,     PERS+784         ; ... y resueltas (por nivel 1..4)
.equ CACHE,     PERS+800        ; caché CIEGA de las últimas 7 cadenas resueltas (slots 0..3 compactos: 8 de EST/NC + 24 de código = 32 c/u = 224)
.equ CACHE2,    PERS+638        ; segundo banco de la caché (solo MODO=1; en MODO=0 ese rango lo usa MGEN)
.equ CACHE_N,   11
.equ CACHE_W,   32
.equ CTMP,      0x4AA0          ; temporal de la caché (32 palabras)
.equ CTMP2,     0x4AC0          ; la cadena actual empaquetada (32 palabras)
.equ CB_W,      0x4AE0          ; módulo condicional en construcción (hasta 17 palabras)
.equ CT_B,      0x7800          ; tabla de condiciones (24 entradas de 4 palabras)
.equ VT_B,      0x7940          ; tabla de valores (8 entradas de 4 palabras); CT_B: 24 condiciones base + 56 de módulo = 80 entradas
.equ NCOND1,    80              ; condiciones que recorre la pasada 1 (24 = sin las de módulo)
.equ VC_C,      VARS+141
.equ VC_E,      VARS+142
.equ VC_PT,     VARS+143
.equ VC_WST,    VARS+144
.equ VC_WRET,   VARS+145
.equ VC_WJZ,    VARS+146
.equ VC_WJM,    VARS+147
.equ VC_I1,     VARS+148
.equ VC_I2,     VARS+149
.equ VC_VA,     VARS+150
.equ VC_VB,     VARS+151
.equ VC_VC,     VARS+152
.equ VC_U,      VARS+153
.equ VC_N,      VARS+155
.equ VC_X,      VARS+156
.equ VC_Y,      VARS+157
.equ VC_T2,     VARS+158
.equ VC_T3,     VARS+159
.equ V_FAST,    VARS+160        ; 1 = solo importa si el error es 0 (búsquedas): se puede cortar apenas se sabe que no
.equ VC_MS,     VARS+161
.equ VC_MF,     VARS+162
.equ VC_MN,     VARS+163
.equ VC_SET,    VARS+164
.equ VC_K,      VARS+165
.equ VC_X2,     VARS+166
.equ VC_CNT,    VARS+167
.equ VC_K2,     VARS+168
.equ NCELL,     14
.equ NCAPA_MOD,  28            ; capas periódicas (c4 mod K) < K2 que prueba buscar_capa (K=2..8, K2=1..K-1); 0 = sin ellas
.equ CELLT,     PERS+624        ; diagnóstico (solo MODO=1): NCELL celdas, cada una [frontera: bits 12..15][n:4 bits 8..11][máscara de los últimos 8 intentos: bits 0..7]
.equ P_CELL,    PERS+766        ; celda de la misión actual (255 = ninguna)
.equ PRESUP_DIAG, 300           ; ciclos máximos para celdas con espera N > 8 (se espera que el buscador no llegue)

.equ VC_A,      VARS+136
.equ VC_S,      VARS+137
.equ VC_I,      VARS+138
.equ VC_J,      VARS+139
.equ VC_W,      VARS+140
.equ MGEN,      PERS+576         ; la misión inventada actual (96 palabras, persistente)
.equ P_CMIS,    PERS+12          ; ciclos gastados en la misión actual
.equ P_PEND,    PERS+13          ; máscara de acertijos que quedaron pendientes
.equ P_MIN,     PERS+10          ; mejor error alcanzado en la misión actual
.equ P_PESOS,   PERS+16          ; 8 palabras
.equ P_EST,     PERS+32          ; 8 palabras: 0 libre, 1 activo
.equ P_NC,      PERS+40          ; 8 palabras: nº de instrucciones
.equ P_MODS,    PERS+64          ; 8 sectores de 16 palabras
.equ P_SOBRE,   PERS+11          ; soluciones descartadas por fallar la prueba (sobreajuste)
.equ P_FB,      PERS+240         ; veces que "combinar-piezas" no pudo armarse
.equ TOPK,      6                ; candidatos que se recuerdan en cada paso voraz
.equ TOPE,      0x4B00           ; errores de los mejores candidatos
.equ TOPN,      0x4B08           ; sus tamaños
.equ TOPW,      0x4B10           ; sus palabras (8 cada uno)
.equ BESTG,      0x4C00           ; mejor cadena de los intentos voraces
.equ SAVEC,     0x4A00           ; copia temporal de la cadena (160 palabras)
.equ P_INT,     PERS+208         ; estadística por tipo de retoque: veces que se propuso
.equ P_REC,     PERS+224         ;                                   veces que logró un récord
.equ P_LIB,     PERS+256         ; biblioteca de habilidades (16 piezas x 18 palabras)
.equ V_SLOT,    VARS+0
.equ V_KIND,    VARS+1
.equ V_MBASE,   VARS+2
.equ V_NEX,     VARS+3
.equ V_ERRT,    VARS+4
.equ V_K,       VARS+5
.equ V_Y,       VARS+6
.equ V_OLD_EST, VARS+7
.equ V_OLD_NC,  VARS+8
.equ V_RUN,     VARS+9
.equ V_TMP,     VARS+10
.equ V_TMP2,    VARS+11
.equ V_OLDERR,  VARS+12
.equ V_TI,      VARS+13
.equ V_PI,      VARS+14
.equ V_NUEVO,   VARS+15
.equ V_DD,      VARS+16
.equ V_D0,      VARS+17
.equ V_ERRC,    VARS+18
.equ V_E1,      VARS+19
.equ V_TMP3,    VARS+20
.equ V_SAVE,    VARS+24          ; 8 palabras
.equ V_PJ,      VARS+40
.equ V_LS,      VARS+41
.equ V_LNC,     VARS+42
.equ V_LPTR,    VARS+43
.equ V_LI,      VARS+44
.equ V_LMIN,    VARS+45
.equ V_LREP,    VARS+46
.equ V_LE,      VARS+47
.equ V_LIDX,    VARS+48
.equ V_PIEZA,   VARS+49
.equ V_SLOT2,   VARS+50
.equ V_DOS,     VARS+51          ; 1 = la propuesta es doble
.equ V_OLD_EST2, VARS+52
.equ V_OLD_NC2, VARS+53
.equ V_K0,      VARS+54
.equ V_K1,      VARS+55
.equ V_EP,      VARS+56
.equ V_ES,      VARS+57
.equ V_EO,      VARS+58
.equ V_EP2,     VARS+59
.equ V_EBEST,   VARS+60
.equ V_EN,      VARS+61
.equ V_EBN,     VARS+62
.equ V_ETMP,    VARS+63
.equ V_ECUR,    VARS+64
.equ V_VI,      VARS+78
.equ V_VBEST,   VARS+79
.equ V_GD,      VARS+80
.equ V_GN,      VARS+81
.equ V_GI,      VARS+82
.equ V_GT,      VARS+83
.equ V_GK,      VARS+84
.equ V_GMAX,    VARS+85
.equ V_GCON,    VARS+86
.equ V_GO0,     VARS+87
.equ V_GJ,      VARS+88
.equ V_PA,      VARS+89
.equ V_PB,      VARS+90
.equ V_PJ2,     VARS+91
.equ V_QN,      VARS+92
.equ V_PCH,     VARS+93
.equ V_FA,      VARS+95
.equ V_FB,      VARS+96
.equ V_FO,      VARS+97
.equ V_FN,      VARS+98
.equ V_FC,      VARS+99
.equ V_PLANT,   VARS+100
.equ V_ITIPO,   VARS+105
.equ V_IE,      VARS+106
.equ V_IE1,     VARS+107
.equ V_ITOT,    VARS+108
.equ V_IP,      VARS+109
.equ V_IG,      VARS+110
.equ V_ILAST,   VARS+111
.equ V_IT,      VARS+112
.equ V_ID,      VARS+113
.equ V_IA,      VARS+114       ; 1 durante la ronda voraz que usa las plantillas nuevas
.equ V_GCV,     VARS+94
.equ VM_T,      VARS+120         ; 1 = tablas de candidatos de memoria ya armadas
.equ VM_F,      VARS+121         ; misión+1 para la que la búsqueda de memoria ya falló
.equ VM_I,      VARS+122
.equ VM_J,      VARS+123
.equ VM_D,      VARS+124
.equ VM_B,      VARS+125
.equ VM_K,      VARS+126
.equ VM_O,      VARS+127
.equ VM_Q,       VARS+134         ; pasada de la búsqueda: 0 = sin máscara (3 módulos), 1 = con máscara (4 módulos)
.equ V_ICAP,     VARS+135         ; tope de turnos del episodio actual
.equ VI_VIOL,   VARS+133         ; semáforo: 1 si se movió durante la espera
.equ SEMA_N,    4                ; turnos de espera del semáforo
.equ VI_OPEN,   VARS+128         ; misión de la puerta: 1 si el botón ya se pisó en este episodio
.equ VI_B,      VARS+129         ; posición del botón en este episodio
.equ VM_P,      VARS+130
.equ VM_CH,     VARS+169
.equ BS_MODS,   0x8100          ; copia de la base (slots 0..3 = 64 palabras) mientras la compone la etapa de la puerta + solo distancia
.equ BS_EST,    0x8140
.equ BS_NC,     0x8144         ; canal que lee la capa periódica (c4 = contador propio, c2 = reloj)
.equ VM_N,      VARS+131
.equ VM_L,      VARS+132
.equ M2_T1,     0x7000           ; reglas  c5 = f(...)   (64)
.equ M2_T2,     0x7200           ; máscaras c5 = g(c5, ...) (16)
.equ M2_T3,     0x7300           ; acciones c7 = h(...)  (36)
.equ M2_T4,     0x7500           ; actualizadores de c6  (7)
.equ M2_T5,     0x7600           ; capas: indicador de espera  c3 = c4 SLT k   (8)
.equ M2_T6,     0x7680           ; capas: duplicar  c3 = c3 + c3   (opcional)
.equ M2_T7,     0x7700           ; capas: aplicar a la acción  c7 = c7 OP c3   (2)
.equ M2_T8,     0x7780           ; capas: contador  c4 = c4 + 1
.equ V_EJ,      VARS+75
.equ V_EW,      VARS+76
.equ V_EWE,     VARS+77
.equ V_EBW,     0x4D00           ; 16 palabras: el mejor candidato

; =====================================================================
;  SECTOR 0: cargador (lo único que el "BIOS" copia por sí solo)
; =====================================================================
.org 0
boot:
    LI r1, 1
boot_l:
    ST r1, r0, DISK_SEC
    MOV r2, r1
    SHLI r2, 8
    ST r2, r0, DISK_ADDR
    LI r3, 1
    ST r3, r0, DISK_CMD
    ADDI r1, 1
    MOV r4, r1
    SLTI r4, KSECT
    JNZ r4, boot_l
    JMP main
boot_fin:                       ; tk59: el resto del sector 0 (que ya esta en memoria) lo usa el autotest

; =====================================================================
;  PROGRAMA PRINCIPAL
; =====================================================================
.org 256
main:
    LI sp, 0x8000
    LI r1, str_banner
    CALL puts
    CALL autotest
.if TECLADO
    CALL tk_iniciar
    CALL modo_teclado           ; no vuelve: apaga al terminar
.else                           ; tk45: el ciclo de MODO=0 solo se arma sin TECLADO
    CALL cargar_estado
    JNZ r1, m_rest
    LI r1, str_nuevo
    CALL puts
    CALL estado_inicial
    LD r1, r0, P_BEST
    JNZ r1, m_sig
    CALL validar_prueba         ; la reconstrucción voraz inicial ya resuelve el entrenamiento
    JNZ r1, m_sob0
    CALL mision_cumplida
    JMP m_sig
m_sob0:
    LI r1, 1
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    JMP m_sig
m_rest:
    LI r1, str_rest
    CALL puts
    CALL fijar_record
    LD r1, r0, P_MIS
    SLTI r1, NTOT
    JZ r1, m_sig
    CALL evaluar                ; el kernel pudo haber cambiado: se revalida el estado contra las misiones actuales
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    LI r2, 0
    ST r2, r0, P_SINMEJ
    JNZ r1, m_sig
    CALL validar_prueba
    JNZ r1, m_sobre
    CALL mision_cumplida        ; la memoria ya resuelve la misión actual
    JMP m_sig
m_sobre:
    LI r1, 1
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
m_sig:
    LD r1, r0, P_ARRANQUES
    ADDI r1, 1
    ST r1, r0, P_ARRANQUES
    CALL imprimir_estado
    LD r1, r0, P_MIS
    SLTI r1, NTOT
    JZ r1, m_nada
    CALL imprimir_mision
m_nada:
    LI r1, 0
    ST r1, r0, V_RUN
bucle:
    LD r1, r0, CLOCK
    LIW r2, LIM_PASOS
    SLT r1, r2
    JZ r1, sin_pasos            ; se acabó el presupuesto de cómputo de este arranque
    LD r1, r0, P_MIS
    SLTI r1, NTOT
    JZ r1, todo_ok
    LD r1, r0, V_RUN
    SLTI r1, MAX_CICLOS
    JZ r1, limite
    LD r1, r0, V_RUN
    ADDI r1, 1
    ST r1, r0, V_RUN
    LD r1, r0, P_CICLO
    ADDI r1, 1
    ST r1, r0, P_CICLO
    LD r1, r0, P_CMIS
    ADDI r1, 1
    ST r1, r0, P_CMIS
    LI r2, MODO
    JNZ r2, bu_pm               ; modo interactivo: todas las misiones tienen presupuesto
    LD r2, r0, P_MIS
    SLTI r2, MIS_VORAZ
    JNZ r2, bu_ev               ; las misiones originales no tienen presupuesto
bu_pm:
    LD r2, r0, P_MIS
    SLTI r2, NMIS
    JZ r2, bu_g
    SLTI r1, PRESUPUESTO
    JMP bu_c
bu_g:
    LI r2, MODO
    JZ r2, bu_g0
    LD r2, r0, MGEN+1           ; modo interactivo: celdas con espera N > 8 (fuera de lo que el buscador cubre) no gastan el presupuesto entero
    SLTI r2, 9
    JNZ r2, bu_g0
    LD r2, r0, MGEN+6
    ANDI r2, 4
    JZ r2, bu_g0
    LD r2, r0, MGEN+6
    ANDI r2, 64
    JNZ r2, bu_g0               ; los periódicos llevan R y P empaquetados en el campo: no es una espera N > 8
    SLTI r1, PRESUP_DIAG
    JMP bu_c
bu_g0:
    SLTI r1, PRESUP_GEN
bu_c:
    JNZ r1, bu_ev
    CALL abandonar_mision
    JMP bucle
bu_ev:
    CALL evolucionar
    LD r1, r0, P_CICLO
    MODI r1, GUARDAR_CADA
    JNZ r1, bucle
    CALL guardar_estado
    JMP bucle
todo_ok:
    LD r1, r0, P_PEND
    JNZ r1, todo_pend
    LI r1, str_todo
    CALL puts
    JMP apagar
todo_pend:
    LI r1, str_pend
    CALL puts
    JMP apagar
sin_pasos:
    LI r1, str_pasos
    CALL puts
    JMP apagar
limite:
    LI r1, str_limite
    CALL puts
apagar:
    CALL guardar_estado
    CALL imprimir_resumen
    LI r1, 1
    ST r1, r0, POWER
    HALT
.endif                          ; tk45

; =====================================================================
;  CONSOLA
; =====================================================================
putc:                           ; r1 = carácter
    ST r1, r0, CON_OUT
    RET
putnl:
    LI r1, 10
    ST r1, r0, CON_OUT
    RET
putsp:
    LI r1, 32
    ST r1, r0, CON_OUT
    RET
.if TECLADO
puts:                           ; tk50: r1 = cadena empaquetada (4 letras por palabra, la primera en los bits bajos), termina en 0; usa r1..r4
    LD r2, r0, PQ_MU            ; tk65: callado
    JNZ r2, puts_x
    PUSH lr
    MOV r2, r1
puts_l:
    LD r3, r2, 0
    LI r4, 4
puts_c:
    MOV r1, r3
    ANDI r1, 255
    JZ r1, puts_f
    ADDI r1, -123               ; tk62: { | } = la letra de la columna 0, 1, 2 (a, b, c si no hay un metodo propio)
    SLTI r1, 3
    JZ r1, puts_n
    MOV r1, r3
    ANDI r1, 255
    LD r1, r1, MP_C-123
    ADDI r1, 97
    JMP puts_o
puts_n:
    MOV r1, r3
    ANDI r1, 255
puts_o:
    ST r1, r0, CON_OUT          ; (lo mismo que putc)
    SHRI r3, 8
    ADDI r4, -1
    JNZ r4, puts_c
    ADDI r2, 1
    JMP puts_l
puts_f:
    POP lr
puts_x:
    RET
.else
puts:                           ; r1 = dirección de cadena terminada en 0
    PUSH lr
    MOV r2, r1
puts_l:
    LD r1, r2, 0
    JZ r1, puts_f
    CALL putc
    ADDI r2, 1
    JMP puts_l
puts_f:
    POP lr
    RET
.endif
putn:                           ; r1 = número (decimal sin signo)
    PUSH lr
    MOV r5, r1
    LI r6, 0
    JNZ r5, pn_ext
    LI r1, 48
    CALL putc
    JMP pn_fin
pn_ext:
    JZ r5, pn_imp
    MOV r2, r5
    MODI r2, 10
    ADDI r2, 48
    PUSH r2
    ADDI r6, 1
    DIVI r5, 10
    JMP pn_ext
pn_imp:
    JZ r6, pn_fin
    POP r1
    CALL putc
    ADDI r6, -1
    JMP pn_imp
pn_fin:
    POP lr
    RET

; =====================================================================
;  UTILIDADES
; =====================================================================
rand:                           ; r1 = xorshift32 (estado persistente)
    LD r1, r0, P_SEED
    MOV r2, r1
    SHLI r2, 13
    XOR r1, r2
    MOV r2, r1
    SHRI r2, 17
    XOR r1, r2
    MOV r2, r1
    SHLI r2, 5
    XOR r1, r2
    ST r1, r0, P_SEED
    RET
rand_n:                         ; r3 = n  ->  r1 = aleatorio en [0, n)
    PUSH lr
    CALL rand
    MOD r1, r3
    POP lr
    RET
copiar:                         ; r1 = origen, r2 = destino, r3 = cantidad
    JZ r3, cop_f
cop_l:
    LD r4, r1, 0
    ST r4, r2, 0
    ADDI r1, 1
    ADDI r2, 1
    ADDI r3, -1
    JNZ r3, cop_l
cop_f:
    RET
armar:                          ; r1=op r2=rd r3=rs r4=imm -> r1 = instrucción
    SHLI r1, 24
    SHLI r2, 20
    OR r1, r2
    SHLI r3, 16
    OR r1, r3
    ANDI r4, 65535
    OR r1, r4
    RET
w_setimm:                       ; r1 = palabra, r2 = imm -> r1
    SHRI r1, 16
    SHLI r1, 16
    ANDI r2, 65535
    OR r1, r2
    RET
w_setop:                        ; r1 = palabra, r2 = opcode -> r1
    SHLI r1, 8
    SHRI r1, 8
    SHLI r2, 24
    OR r1, r2
    RET

; =====================================================================
;  VERIFICADOR  -  la seguridad del sistema
;  r1 = dirección de las instrucciones, r2 = cantidad   ->   r1 = 0 si es
;  ejecutable, o el código del primer problema:
;   1 tamaño   2 instrucción no permitida   3 registro prohibido
;   4 escritura prohibida   5 lectura prohibida   6 salto no permitido
;   7 no termina en RET   8 bucle sin cota demostrable
; =====================================================================
verificar:
    MOV r10, r1
    MOV r11, r2
    MOV r3, r11
    SLTI r3, 2
    JNZ r3, v_e1
    MOV r3, r11
    SLTI r3, 17                 ; máximo 16 instrucciones (un sector)
    JZ r3, v_e1
    LI r9, 0
v_lazo:
    MOV r3, r9
    SLT r3, r11
    JZ r3, v_fin
    MOV r4, r10
    ADD r4, r9
    LD r4, r4, 0                ; r4 = instrucción
    MOV r5, r4
    SHRI r5, 24                 ; r5 = opcode
    MOV r3, r5
    SLTI r3, NOPS
    JZ r3, v_e2
    LD r6, r5, CLASES           ; r6 = clase del opcode
    JZ r6, v_e2
    MOV r7, r4
    SHRI r7, 20
    ANDI r7, 15                 ; r7 = rd
    MOV r8, r4
    SHRI r8, 16
    ANDI r8, 15                 ; r8 = rs
    ANDI r4, 65535              ; r4 = imm
    MOV r3, r6
    SEQI r3, 1
    JZ r3, v_c2
    JZ r7, v_e3                 ; clase 1: destino debe ser r1..r7
    MOV r3, r7
    SLTI r3, 8
    JZ r3, v_e3
    JMP v_sig
v_c2:
    MOV r3, r6
    SEQI r3, 2
    JZ r3, v_c3
    JNZ r8, v_e4                ; ST: base debe ser r0 (dirección constante)
    MOV r3, r4
    SLTI r3, CH+1
    JNZ r3, v_e4                ; ... y estar en c1..c7
    MOV r3, r4
    SLTI r3, CH+8
    JZ r3, v_e4
    JMP v_sig
v_c3:
    MOV r3, r6
    SEQI r3, 3
    JZ r3, v_c4
    MOV r3, r4
    SHRI r3, 15
    JZ r3, v_c3f                ; desplazamiento positivo: salto normal hacia adelante
    MOV r3, r5                  ; negativo: solo JNZ, y se valida como BUCLE más abajo
    SEQI r3, OP_JNZ
    JZ r3, v_e6
    JMP v_sig
v_c3f:
    MOV r12, r11                ; salto: desplazamiento 0 .. n-2-i (solo adelante)
    SUB r12, r9
    ADDI r12, -2
    MOV r3, r12
    SLT r3, r4
    JNZ r3, v_e6
    JMP v_sig
v_c4:
    MOV r3, r6
    SEQI r3, 4
    JNZ r3, v_sig               ; RET
    JZ r7, v_e5                 ; clase 5 (LD): destino r1..r7, base r0, dirección en c0..c7
    MOV r3, r7
    SLTI r3, 8
    JZ r3, v_e5
    JNZ r8, v_e5
    MOV r3, r4
    SLTI r3, CH
    JNZ r3, v_e5
    MOV r3, r4
    SLTI r3, CH+8
    JZ r3, v_e5
v_sig:
    ADDI r9, 1
    JMP v_lazo
v_fin:
    ; ---- 2ª pasada: ¿los saltos hacia atrás son BUCLES ACOTADOS?  Se permite UN bucle con esta forma:
    ;        ANDI c, M        (M <= 15: el contador no pasa de M)
    ;        JZ   c, salida   (guarda: con 0 no entra)
    ;   t:   ...cuerpo (no escribe c; nadie salta desde afuera hacia adentro)...
    ;        ADDI c, -1
    ;        JNZ  c, t
    ;   Así el bucle da como mucho M vueltas y el módulo siempre termina.
    LI r9, 0
    LI r12, 0
v2_l:
    MOV r3, r9
    SLT r3, r11
    JZ r3, v2_fin
    MOV r4, r10
    ADD r4, r9
    LD r4, r4, 0
    MOV r5, r4
    SHRI r5, 24
    SEQI r5, OP_JNZ
    JZ r5, v2_sig
    MOV r5, r4
    ANDI r5, 65535
    MOV r3, r5
    SHRI r3, 15
    JZ r3, v2_sig               ; salto hacia adelante: nada que comprobar aquí
    ADDI r12, 1                 ; salto hacia atrás: es un bucle
    MOV r3, r12
    SLTI r3, 2
    JZ r3, v_e8                 ; solo un bucle por módulo
    LI r6, 0
    SUB r6, r5
    ANDI r6, 65535              ; r6 = distancia hacia atrás
    MOV r7, r9
    ADDI r7, 1
    SUB r7, r6                  ; r7 = t (destino del salto)
    MOV r3, r7
    SLT r3, r9
    JZ r3, v_e8                 ; t debe estar antes del salto
    MOV r3, r7
    SLTI r3, 2
    JNZ r3, v_e8                ; hacen falta dos instrucciones antes de t
    MOV r8, r4
    SHRI r8, 20
    ANDI r8, 15                 ; r8 = registro contador
    MOV r3, r10                 ; (a) la instrucción anterior es  ADDI contador, -1
    ADD r3, r9
    LD r3, r3, -1
    MOV r2, r8
    SHLI r2, 20
    ORI r2, 65535
    LI r1, OP_ADDI
    SHLI r1, 24
    OR r2, r1
    SUB r2, r3
    JNZ r2, v_e8
    MOV r3, r10                 ; (b) antes de t hay una guarda  JZ contador
    ADD r3, r7
    LD r3, r3, -1
    SHRI r3, 20
    MOV r2, r8
    LI r1, OP_JZ
    SHLI r1, 4
    OR r2, r1
    SUB r2, r3
    JNZ r2, v_e8
    MOV r3, r10                 ; (c) y antes de la guarda,  ANDI contador, M  con M <= 15
    ADD r3, r7
    LD r3, r3, -2
    MOV r5, r3
    ANDI r5, 65535
    SHRI r3, 20
    MOV r2, r8
    LI r1, OP_ANDI
    SHLI r1, 4
    OR r2, r1
    SUB r2, r3
    JNZ r2, v_e8
    MOV r3, r5
    SLTI r3, 16
    JZ r3, v_e8
    MOV r13, r7                 ; (d) el cuerpo no escribe el contador
v2_b:
    MOV r3, r9
    ADDI r3, -1
    MOV r2, r13
    SLT r2, r3
    JZ r2, v2_bf
    MOV r3, r10
    ADD r3, r13
    LD r3, r3, 0
    MOV r2, r3
    SHRI r2, 24
    LD r2, r2, CLASES
    MOV r1, r2
    SEQI r1, 1
    SEQI r2, 5
    OR r1, r2
    JZ r1, v2_bn
    SHRI r3, 20
    ANDI r3, 15
    SEQ r3, r8
    JNZ r3, v_e8
v2_bn:
    ADDI r13, 1
    JMP v2_b
v2_bf:
    LI r13, 0                   ; (e) nadie salta desde antes hacia adentro (se saltaría la cota)
v2_j:
    MOV r2, r13
.if TECLADO
    SLT r2, r9                  ; tk70: (f) y nadie salta desde adentro justo al JNZ: se saltaria la resta, y no terminaria nunca
.else
    SLT r2, r7
.endif
    JZ r2, v2_sig
    MOV r3, r10
    ADD r3, r13
    LD r3, r3, 0
    MOV r2, r3
    SHRI r2, 24
    LD r2, r2, CLASES
    SEQI r2, 3
    JZ r2, v2_jn
    ANDI r3, 65535
    ADD r3, r13
    ADDI r3, 1                  ; r3 = destino del salto
    MOV r2, r7
    ADDI r2, -1                 ; r2 = t-1 (la guarda)
    MOV r1, r3
    SLT r1, r2
    JNZ r1, v2_jn               ; cae antes de la cota: ok
    MOV r1, r9
    SLT r1, r3
    JNZ r1, v2_jn               ; cae después del bucle: ok
.if TECLADO
    MOV r1, r13
    SLT r1, r7
    JNZ r1, v_e8                ; desde antes, cae dentro del bucle: prohibido
    SUB r3, r9
v2_res:
    JZ r3, v_e8                 ; desde adentro, cae en el JNZ: prohibido (en otro lado del cuerpo, si)
.else
    JMP v_e8                    ; cae dentro del bucle: prohibido
.endif
v2_jn:
    ADDI r13, 1
    JMP v2_j
v2_sig:
    ADDI r9, 1
    JMP v2_l
v2_fin:
    MOV r4, r10
    ADD r4, r11
    LD r4, r4, -1
    SHRI r4, 24
    SEQI r4, OP_RET
    JZ r4, v_e7
    LI r1, 0
    RET
v_e1: LI r1, 1
    RET
v_e2: LI r1, 2
    RET
v_e3: LI r1, 3
    RET
v_e4: LI r1, 4
    RET
v_e5: LI r1, 5
    RET
v_e6: LI r1, 6
    RET
v_e7: LI r1, 7
    RET
v_e8: LI r1, 8
    RET

; clase de cada opcode: 0 prohibido, 1 escribe rd (r1..r7), 2 ST, 3 salto, 4 RET, 5 LD
CLASES:
    .word 0,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1,1
    .word 1,1,1,1,1,1,1,1,1,1,1
    .word 5,2,3,3,3,0,0,4,0

; =====================================================================
;  AUTOTEST: el sistema prueba su propio verificador al arrancar
; =====================================================================
autotest:
    PUSH lr
    LI r1, str_at
    CALL puts
    LI r1, 0
    ST r1, r0, V_TI
at_l:
    LD r1, r0, V_TI
    SLTI r1, N_TESTS
    JZ r1, at_fin
    LD r2, r0, V_TI
    SHLI r2, 2
    ADDI r2, TESTS
    ST r2, r0, V_TMP
    LD r1, r2, 0
    LD r2, r2, 1
    CALL verificar
    ST r1, r0, V_TMP2
    LD r2, r0, V_TMP
    LD r3, r2, 2
    LD r4, r0, V_TMP2
    SEQ r3, r4
    JZ r3, at_mal
    LI r1, str_ok
    JMP at_p
at_mal:
    LI r1, str_fallo
at_p:
    CALL puts
    LD r2, r0, V_TMP
    LD r1, r2, 3
    CALL puts
    LI r1, str_flecha
    CALL puts
    LD r1, r0, V_TMP2
    JNZ r1, at_rech
    LI r1, str_acept
    CALL puts
    JMP at_sig
at_rech:
    LI r1, str_rech
    CALL puts
    LD r1, r0, V_TMP2
    ADDI r1, -1
    LD r1, r1, MOTIVOS
    CALL puts
at_sig:
    CALL putnl
    LD r1, r0, V_TI
    ADDI r1, 1
    ST r1, r0, V_TI
    JMP at_l
at_fin:
    POP lr
    RET

.if TECLADO
.equ N_TESTS, 23
.else
.equ N_TESTS, 22
.endif
.if TECLADO                     ; tk59: en el modo teclado, en el lugar libre del sector 0
at_volver:
.org boot_fin
.endif
TESTS:                          ; dirección, nº instr., código esperado, nombre
    .word t_ok, t_ok_f-t_ok, 0, n_ok
    .word t_disco, t_disco_f-t_disco, 4, n_disco
    .word t_kern, t_kern_f-t_kern, 4, n_kern
    .word t_calc, t_calc_f-t_calc, 4, n_calc
    .word t_lr, t_lr_f-t_lr, 3, n_lr
    .word t_r8, t_r8_f-t_r8, 3, n_r8
    .word t_bucle, t_bucle_f-t_bucle, 6, n_bucle
    .word t_call, t_call_f-t_call, 2, n_call
    .word t_sinret, t_sinret_f-t_sinret, 7, n_sinret
    .word t_opc, t_opc_f-t_opc, 2, n_opc
    .word t_lee, t_lee_f-t_lee, 5, n_lee
    .word t_halt, t_halt_f-t_halt, 2, n_halt
    .word t_largo, t_largo_f-t_largo, 1, n_largo
    .word t_bok, t_bok_f-t_bok, 0, n_bok
    .word t_bsin, t_bsin_f-t_bsin, 8, n_bsin
    .word t_bgran, t_bgran_f-t_bgran, 8, n_bgran
    .word t_bpis, t_bpis_f-t_bpis, 8, n_bpis
    .word t_bsalto, t_bsalto_f-t_bsalto, 8, n_bsalto
    .word t_bdos, t_bdos_f-t_bdos, 8, n_bdos
    .word t_bsube, t_bsube_f-t_bsube, 8, n_bsube
    .word t_bguarda, t_bguarda_f-t_bguarda, 8, n_bguarda
    .word t_bguarda2, t_bguarda2_f-t_bguarda2, 8, n_bguarda2
.if TECLADO
    .word t_bresta, t_bresta_f-t_bresta, 8, n_bresta   ; tk70
.endif

t_ok:
    LD r1, r0, CH
    LI r2, 3
    MUL r1, r2
    ST r1, r0, CH+1
    RET
t_ok_f:
t_disco:
    LI r1, 2
    ST r1, r0, DISK_CMD
    RET
t_disco_f:
t_kern:
    LI r1, 7
    ST r1, r0, P_SEED
    RET
t_kern_f:
t_calc:
    LD r2, r0, CH
    ST r1, r2, 0
    RET
t_calc_f:
t_lr:
    LI r14, 0
    RET
t_lr_f:
t_r8:
    LI r8, 5
    RET
t_r8_f:
t_bucle:
    ADDI r1, 1
    JMP t_bucle
    RET
t_bucle_f:
t_call:
    CALL putc
    RET
t_call_f:
t_sinret:
    LI r1, 1
    ADDI r1, 2
t_sinret_f:
t_opc:
    .word 0x7F000000
    RET
t_opc_f:
t_lee:
    LD r1, r0, P_SEED
    RET
t_lee_f:
t_halt:
    HALT
    RET
t_halt_f:
t_largo:
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    ADDI r1, 1
    RET
t_largo_f:
t_bok:                          ; bucle legítimo: suma contador..1, con cota 7
    LI r1, 0
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bok_x
t_bok_h:
    ADD r1, r3
    ADDI r3, -1
    JNZ r3, t_bok_h
t_bok_x:
    ST r1, r0, CH+7
    RET
t_bok_f:
t_bsin:                         ; sin cota: podría dar 4000 millones de vueltas
    LI r1, 0
    LD r3, r0, CH
    JZ r3, t_bsin_x
t_bsin_h:
    ADD r1, r3
    ADDI r3, -1
    JNZ r3, t_bsin_h
t_bsin_x:
    ST r1, r0, CH+7
    RET
t_bsin_f:
t_bgran:                        ; cota 255: demasiado grande
    LI r1, 0
    LD r3, r0, CH
    ANDI r3, 255
    JZ r3, t_bgran_x
t_bgran_h:
    ADD r1, r3
    ADDI r3, -1
    JNZ r3, t_bgran_h
t_bgran_x:
    ST r1, r0, CH+7
    RET
t_bgran_f:
t_bpis:                         ; el cuerpo reescribe el contador: nunca termina
    LI r1, 0
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bpis_x
t_bpis_h:
    ADD r1, r3
    LI r3, 9
    ADDI r3, -1
    JNZ r3, t_bpis_h
t_bpis_x:
    ST r1, r0, CH+7
    RET
t_bpis_f:
t_bsalto:                       ; salta desde afuera al cuerpo, evitando la cota
    LI r3, 100
    JZ r1, t_bsalto_d
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bsalto_x
t_bsalto_h:
    ADD r1, r3
t_bsalto_d:
    ADD r1, r1
    ADDI r3, -1
    JNZ r3, t_bsalto_h
t_bsalto_x:
    ST r1, r0, CH+7
    RET
t_bsalto_f:
t_bdos:                         ; dos bucles seguidos
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bdos_a
t_bdos_h1:
    ADD r1, r3
    ADDI r3, -1
    JNZ r3, t_bdos_h1
t_bdos_a:
    LD r4, r0, CH
    ANDI r4, 7
    JZ r4, t_bdos_x
t_bdos_h2:
    ADD r1, r4
    ADDI r4, -1
    JNZ r4, t_bdos_h2
t_bdos_x:
    ST r1, r0, CH+7
    RET
t_bdos_f:
t_bsube:                        ; el contador sube en vez de bajar: infinito
    LI r1, 0
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bsube_x
t_bsube_h:
    ADD r1, r3
    ADDI r3, 1
    JNZ r3, t_bsube_h
t_bsube_x:
    ST r1, r0, CH+7
    RET
t_bsube_f:
t_bguarda:                      ; la guarda JZ salta a la instrucción SIGUIENTE (adentro del bucle):
    LI r1, 0                    ; con c0 = 0 entraría con contador 0 y daría 4000 millones de vueltas
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bguarda_h
t_bguarda_h:
    ADD r1, r3
    ADDI r3, -1
    JNZ r3, t_bguarda_h
    ST r1, r0, CH+7
    RET
t_bguarda_f:
t_bguarda2:                     ; la guarda JZ salta a mitad del cuerpo (también adentro)
    LI r1, 0
    LD r3, r0, CH
    ANDI r3, 7
    JZ r3, t_bguarda2_m
t_bguarda2_h:
    ADD r1, r3
t_bguarda2_m:
    ADD r1, r1
    ADDI r3, -1
    JNZ r3, t_bguarda2_h
    ST r1, r0, CH+7
    RET
t_bguarda2_f:
.if TECLADO
t_bresta:                       ; tk70: un salto adentro del bucle cae justo en el JNZ: se saltea la resta
    ANDI r3, 15
    JZ r3, t_bresta_x
t_bresta_h:
    JMP t_bresta_n
    ADDI r3, -1
t_bresta_n:
    JNZ r3, t_bresta_h
t_bresta_x:
    RET
t_bresta_f:
n_bresta:   .str "bucle que se saltea la resta"
at_final:                       ; (tiene que ser 256 o menos)
.org at_volver
.endif

; =====================================================================
;  EVALUADOR: error total de la cadena de módulos en la misión actual
; =====================================================================
; Aptitud = error absoluto + 3 * error de FORMA.  El error de forma mide cuánto
; se parece la curva de salida a la esperada ignorando un desfase constante
; (se resta la diferencia del primer ejemplo). Así el sistema primero aprende
; la forma y luego la corrige con un módulo de ajuste.
; =====================================================================
;  MISIONES INTERACTIVAS POR TURNOS
;  Una línea de L celdas con paredes en los extremos. El agente parte de s; la meta está en g.
;  Cada turno el agente VE solo: c0 = distancia a la meta, c1 = su última acción, c2 = número de turno,
;  c3 = pared a la izquierda, c4 = pared a la derecha. La cadena de módulos corre una vez por turno y la
;  acción es c7 (0 = izquierda, 1 = derecha, otro = quieto). c6 es MEMORIA: se conserva entre los turnos
;  de un episodio y se borra al empezar el siguiente. Error = suma de las distancias finales (0 = llegó siempre).
; =====================================================================
.if MODO
evaluar_int:                    ; r1 = 0 episodios de entrenamiento, 1 = de prueba  ->  r1 = suma de distancias finales
    PUSH lr
    ST r1, r0, V_ITIPO
    CALL base_mision
    ST r1, r0, V_MBASE
    LD r2, r1, 2
    LD r3, r1, 3
    LD r4, r0, V_ITIPO
    JNZ r4, ei_t
    LI r5, 0
    ST r5, r0, V_IE
    ST r2, r0, V_IE1
    JMP ei_go
ei_t:
    ST r2, r0, V_IE
    ADD r2, r3
    ST r2, r0, V_IE1
ei_go:
    LI r1, 0
    ST r1, r0, V_ITOT
ei_ep:
    LD r1, r0, V_IE
    LD r2, r0, V_IE1
    SLT r1, r2
    JZ r1, ei_fin
    LD r1, r0, V_MBASE
    LD r2, r0, V_IE
    SHLI r2, 1
    ADD r1, r2
    LD r3, r1, 7                ; s
    LD r4, r1, 8                ; g  (misión de la puerta: g + 16*botón)
    ST r3, r0, V_IP
    LD r5, r0, V_MBASE
    LD r5, r5, 6
    ANDI r5, 2
    LI r6, 0
    ST r6, r0, VI_OPEN
    ST r6, r0, VI_VIOL
    JZ r5, ei_ng2
    MOV r6, r4
    SHRI r6, 4
    ST r6, r0, VI_B
    ANDI r4, 15
ei_ng2:
    ST r4, r0, V_IG
    CALL cap_ep
    ST r1, r0, V_ICAP           ; tope de turnos de ESTE episodio
    LI r1, 1
    ST r1, r0, V_ILAST
    LI r1, 0
    ST r1, r0, V_IT
    ST r1, r0, CH+6             ; la memoria empieza vacía en cada episodio
    ST r1, r0, CH+4             ; (c4 es la segunda memoria en puertas y semáforos)
ei_tl:
    LD r2, r0, V_ICAP           ; turnos máximos de este episodio
    LD r3, r0, V_IT
    SLT r3, r2
    JZ r3, ei_ef
    LD r3, r0, V_IP
    LD r2, r0, V_IG
    SUB r3, r2
    CALL absdif
    ST r1, r0, V_ID
    JZ r1, ei_ef                ; llegó a la meta
    LD r2, r0, V_FAST
    JZ r2, ei_nf
    LD r2, r0, VI_VIOL          ; búsqueda: una multa ya garantiza error != 0
    JNZ r2, ei_ef
    LD r2, r0, V_ICAP
    LD r3, r0, V_IT
    SUB r2, r3
    SLT r2, r1                  ; ¿quedan menos turnos que casillas por recorrer? imposible llegar
    JNZ r2, ei_ef
ei_nf:
    ST r1, r0, CH+0             ; observación: distancia
    LD r1, r0, V_ILAST
    ST r1, r0, CH+1            ;               última acción
    LD r1, r0, V_IT
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 1
    JZ r2, ei_ck
    LI r1, 0                    ; misión SIN RELOJ: el agente no sabe en qué turno está
ei_ck:
    ST r1, r0, CH+2            ;               turno
    LD r1, r0, V_IP
    SEQI r1, 0
    ST r1, r0, CH+3            ;               pared izquierda
    LD r1, r0, V_MBASE
    LD r2, r1, 4
    ADDI r2, -1
    LD r1, r0, V_IP
    SUB r1, r2
    SEQI r1, 0
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 6
    JNZ r2, ei_nw4              ; puertas y semáforos: c4 es la 2ª memoria persistente, no se pisa con el sensor de pared
    ST r1, r0, CH+4            ;               pared derecha
ei_nw4:
    LI r1, 0
    ST r1, r0, CH+5
    ST r1, r0, CH+7
    LD r1, r0, V_MBASE
    LD r1, r1, 6
    ANDI r1, 2
    JZ r1, ei_nd                ; misión de la puerta: sensores de dirección (c0 botón, c1 sobre el botón, c2 meta)
    LD r1, r0, V_IP
    LD r2, r0, VI_B
    MOV r3, r1
    SEQ r3, r2
    MOV r5, r3                  ; r5 = 1 si está sobre el botón
    ST r3, r0, CH+1             ; c1 = 1 sobre el botón (sensor 0/1 común)
    MOV r3, r1
    SLT r3, r2
    JZ r5, ei_n2
    LD r6, r0, V_MBASE
    LD r6, r6, 6
    ANDI r6, 16                 ; bit 4 de las banderas = puerta SIN pista
    JNZ r6, ei_n2
    LI r6, PISTA_BOTON
    JZ r6, ei_n2                ; sin pista: c0 sigue siendo solo "¿el botón está a la derecha?" y hay que CONSTRUIR el 2 desde c1
    LI r3, 2                    ; c0 = 2 sobre el botón (= "quedarse quieto": así se pulsa)
ei_n2:
    ST r3, r0, CH+0
    LD r2, r0, V_IG
    MOV r3, r1
    SLT r3, r2
    ST r3, r0, CH+2
    LI r4, 0
    ST r4, r0, CH+3             ; (c3 es scratch; c4 NO se toca: persiste entre turnos)
    LD r1, r0, V_MBASE          ; puerta con SOLO DISTANCIA: c0 = distancia al botón, c1 = última acción, c2 = distancia a la meta, c3 = 0
    LD r1, r1, 6
    ANDI r1, 32
    JZ r1, ei_nd
    LD r3, r0, V_IP
    LD r2, r0, VI_B
    SUB r3, r2
    CALL absdif
    ST r1, r0, CH+0
    LD r1, r0, V_ILAST
    ST r1, r0, CH+1
    LD r1, r0, V_ID
    ST r1, r0, CH+2
ei_nd:
    LD r1, r0, V_MBASE
    LD r1, r1, 6
    ANDI r1, 4
    JZ r1, ei_ns                ; misión del semáforo: solo se ve de qué lado está la meta (c0)
    LD r1, r0, V_MBASE
    LD r1, r1, 6
    ANDI r1, 2
    JNZ r1, ei_ns               ; semáforo + puerta: los sensores son los de la puerta (solo rige la multa)
    LD r1, r0, V_MBASE
    LD r1, r1, 6
    ANDI r1, 32
    JNZ r1, ei_ns               ; semáforo con SOLO DISTANCIA: c0 = distancia y c1 = última acción, como en la línea
    LD r1, r0, V_IP
    LD r2, r0, V_IG
    SLT r1, r2
    ST r1, r0, CH+0
    LI r4, 0
    ST r4, r0, CH+1
    LD r1, r0, V_MBASE
    LD r1, r1, 6
    ANDI r1, 64
    JNZ r1, ei_pc               ; semáforo periódico: c2 conserva el reloj (si la misión lo tiene)
    ST r4, r0, CH+2
ei_pc:
    ST r4, r0, CH+3
ei_ns:
    CALL correr_cadena
    LD r1, r0, CH+7             ; la acción
    ST r1, r0, V_IA
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 2
    JZ r2, ei_np                ; misión de la puerta: el botón se PULSA quedándose quieto encima
    MOV r3, r1
    SLTI r3, 2
    JNZ r3, ei_np
    LD r2, r0, V_IP
    LD r3, r0, VI_B
    SEQ r2, r3
    JZ r2, ei_np
    LI r3, 1
    ST r3, r0, VI_OPEN          ; la puerta queda abierta (el agente no lo ve)
ei_np:
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 4
    JZ r2, ei_nv
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 64
    JZ r2, ei_npd
    LD r3, r0, V_MBASE          ; semáforo periódico: rojo cuando (turno mod P) < R   (campo 1 = R + 16*P)
    LD r3, r3, 1
    MOV r4, r3
    SHRI r4, 4
    ANDI r3, 15
    LD r2, r0, V_IT
    MOD r2, r4
    SLT r2, r3
    JZ r2, ei_nv
    JMP ei_chk
ei_npd:
    LD r2, r0, V_IT
    LD r3, r0, V_MBASE
    LD r3, r3, 1                ; turnos de espera de ESTA misión (campo 1 del descriptor)
    SLT r2, r3
    JZ r2, ei_nv
ei_chk:
    MOV r3, r1
    SLTI r3, 2
    JZ r3, ei_nv
    LI r3, 1
    ST r3, r0, VI_VIOL          ; se movió con el semáforo en rojo
ei_nv:
    JNZ r1, ei_nl
    LD r2, r0, V_IP             ; izquierda (la pared lo frena)
    JZ r2, ei_ul
    ADDI r2, -1
    CALL pu_ok
    JZ r1, ei_ul                ; la puerta cerrada lo frena
    ST r2, r0, V_IP
ei_ul:
    LI r2, 0
    ST r2, r0, V_ILAST
    JMP ei_nx
ei_nl:
    LD r1, r0, V_IA
    SEQI r1, 1
    JZ r1, ei_nx                ; cualquier otra cosa: se queda quieto
    LD r2, r0, V_IP
    ADDI r2, 1
    LD r3, r0, V_MBASE
    LD r3, r3, 4
    MOV r4, r2
    SLT r4, r3
    JZ r4, ei_ur                ; la pared de la derecha lo frena
    CALL pu_ok
    JZ r1, ei_ur                ; la puerta cerrada lo frena
    ST r2, r0, V_IP
ei_ur:
    LI r2, 1
    ST r2, r0, V_ILAST
ei_nx:
    LD r1, r0, V_IT
    ADDI r1, 1
    ST r1, r0, V_IT
    JMP ei_tl
ei_ef:
    LD r3, r0, V_IP
    LD r2, r0, V_IG
    SUB r3, r2
    CALL absdif
    LD r3, r0, VI_VIOL
    MULI r3, 10
    ADD r1, r3                  ; multa por moverse en rojo
    LD r2, r0, V_ITOT
    ADD r2, r1
    ST r2, r0, V_ITOT
    LD r1, r0, V_FAST
    JZ r1, ei_nq
    LD r1, r0, V_ITOT
    JNZ r1, ei_fin              ; búsqueda: con un episodio fallido ya no hace falta seguir
ei_nq:
    LD r1, r0, V_IE
    ADDI r1, 1
    ST r1, r0, V_IE
    JMP ei_ep
ei_fin:
    LD r1, r0, V_ITOT
    POP lr
    RET

cap_ep:                         ; -> r1 = tope de turnos del episodio. Misiones con bandera 8 (generadas): el tope es lo mínimo
    PUSH lr                     ;    que necesita una política con memoria, así ningún barrido con reloj alcanza.
    LD r1, r0, V_MBASE
    LD r2, r1, 6
    MOV r3, r2
    ANDI r3, 8
    JNZ r3, ce_g
    LD r1, r1, 5                ; misiones fijas: el tope global de la misión
    POP lr
    RET
ce_g:
    ANDI r2, 2
    JNZ r2, ce_p
    LD r3, r0, V_IP
    LD r2, r0, V_IG
    SUB r3, r2
    CALL absdif
    ST r1, r0, V_TMP2           ; d = |s - g|
    LD r1, r0, V_MBASE
    LD r2, r1, 6
    ANDI r2, 4
    JZ r2, ce_l
    LD r2, r1, 6
    ANDI r2, 64
    JNZ r2, ce_per
    LD r2, r1, 1                ; semáforo: esperar N y caminar directo
    LD r1, r0, V_TMP2
    ADD r1, r2
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 32
    JZ r2, ce_sn
    ADDI r1, 3                  ; solo distancia: hace falta un paso de prueba, como en la línea
ce_sn:
    POP lr
    RET
ce_l:
    LD r1, r0, V_TMP2           ; línea: d + 3 (permite un paso de prueba hacia el lado equivocado)
    ADDI r1, 3
    POP lr
    RET
ce_p:
    LD r3, r0, V_MBASE
    LD r3, r3, 6
    ANDI r3, 64
    JNZ r3, ce_pp               ; periódico + puerta: simulación de tres tramos
    LD r3, r0, V_IP             ; puerta: ir al botón, pulsar (1 turno), ir a la meta
    LD r2, r0, VI_B
    SUB r3, r2
    CALL absdif
    ST r1, r0, V_TMP2
    LD r3, r0, VI_B
    LD r2, r0, V_IG
    SUB r3, r2
    CALL absdif
    LD r2, r0, V_TMP2
    ADD r1, r2
    ADDI r1, 1
    LD r2, r0, V_MBASE
    LD r3, r2, 6
    ANDI r3, 32
    JZ r3, ce_pg
    ADDI r1, 4                  ; puerta con solo distancia: pasos de prueba antes del botón y después de abrir
ce_pg:
    LD r2, r0, V_MBASE
    LD r3, r2, 6
    ANDI r3, 4
    JZ r3, ce_pf                ; semáforo + puerta: primero hay que esperar N turnos
    LD r3, r2, 1
    ADD r1, r3
    LD r3, r0, V_IP
    LD r2, r0, VI_B
    SEQ r3, r2
    JZ r3, ce_pf
    ADDI r1, -1                 ; si arranca sobre el botón, esperar encima ya lo pulsa
ce_pf:
    POP lr
    RET

ce_pp:                          ; periódico + puerta: caminar a B solo en verde, 1 turno quieto (pulsa aunque sea rojo), caminar a g; el reloj no se reinicia
    LD r3, r0, V_IP
    LD r2, r0, VI_B
    SUB r3, r2
    CALL absdif
    PUSH r1
    LD r3, r0, VI_B
    LD r2, r0, V_IG
    SUB r3, r2
    CALL absdif
    MOV r6, r1                  ; d2 = |B - g|
    POP r7                      ; d1 = |s - B|
    LD r4, r0, V_MBASE
    LD r4, r4, 1
    MOV r5, r4
    SHRI r5, 4                  ; P
    ANDI r4, 15                 ; R
    LI r1, 0                    ; t
cp_1:
    JZ r7, cp_p
    MOV r3, r1
    MOD r3, r5
    SLT r3, r4
    JNZ r3, cp_1w
    ADDI r7, -1
cp_1w:
    ADDI r1, 1
    JMP cp_1
cp_p:
    ADDI r1, 1
cp_2:
    JZ r6, ce_pf
    MOV r3, r1
    MOD r3, r5
    SLT r3, r4
    JNZ r3, cp_2w
    ADDI r6, -1
cp_2w:
    ADDI r1, 1
    JMP cp_2

ce_per:                         ; semáforo periódico: tope = turnos de la política ideal (espera en rojo, avanza en verde)
    LD r1, r0, V_TMP2           ; casillas que faltan
    LD r2, r0, V_MBASE
    LD r2, r2, 6
    ANDI r2, 32
    JZ r2, ce_pn
    ADDI r1, 2                  ; solo distancia: dos pasos de más (uno de prueba hacia el lado equivocado y la vuelta), cada uno con su espera
ce_pn:
    LD r4, r0, V_MBASE
    LD r4, r4, 1
    MOV r5, r4
    SHRI r5, 4                  ; P
    ANDI r4, 15                 ; R
    LI r2, 0                    ; t
ce_pl:
    JZ r1, ce_pf2
    MOV r3, r2
    MOD r3, r5
    SLT r3, r4
    JNZ r3, ce_pw
    ADDI r1, -1
ce_pw:
    ADDI r2, 1
    JMP ce_pl
ce_pf2:
    MOV r1, r2
    POP lr
    RET

pu_ok:                          ; r2 = casilla a la que quiere ir -> r1 = 1 si puede (la puerta cerrada es una pared)
    LD r1, r0, V_MBASE
    LD r3, r1, 6
    ANDI r3, 2
    JZ r3, pu_y
    LD r3, r1, 4
    SHRI r3, 1                  ; la puerta está en la casilla L/2
    SEQ r3, r2
    JZ r3, pu_y
    LD r1, r0, VI_OPEN
    RET
pu_y:
    LI r1, 1
    RET

.endif
base_mision:                    ; -> r1 = dirección de la misión actual (tabla fija, la misión inventada, o una misión interactiva)
    LD r1, r0, P_MIS
    LI r2, MODO
    JNZ r2, bm_i
    MOV r2, r1
    SLTI r2, NMIS
    JZ r2, bm_g
    MULI r1, ME
    ADDI r1, MISIONES
    RET
bm_g:
    LI r1, MGEN
    RET
bm_i:
    MOV r2, r1
    SLTI r2, NMIS
    JZ r2, bm_ig                ; las misiones que inventa el sistema viven en MGEN
    MULI r1, EINT
    ADDI r1, INTMIS
    RET
bm_ig:
    LI r1, MGEN
    RET

evaluar:                        ; -> r1 = aptitud sobre los ejemplos de ENTRENAMIENTO (0 = los resuelve todos)
    PUSH lr
    LI r1, MODO
    JZ r1, ev_est
    LI r1, 0
    CALL evaluar_int            ; misiones interactivas: se simulan los episodios de entrenamiento
    POP lr
    RET
ev_est:
    CALL base_mision
    ST r1, r0, V_MBASE
    LI r2, 0
    ST r2, r0, V_K0
    LD r2, r1, 2                ; ejemplos de entrenamiento
    ST r2, r0, V_K1
    CALL eval_rango
    POP lr
    RET

validar_prueba:                 ; -> r1 = 0 si la cadena TAMBIÉN resuelve los ejemplos de PRUEBA,
    PUSH lr                     ;    que nunca se usaron para buscar (si no, memorizó)
    LI r1, MODO
    JZ r1, vp_est
    LI r1, 1
    CALL evaluar_int            ; misiones interactivas: se simulan los episodios de PRUEBA
    POP lr
    RET
vp_est:
    CALL base_mision
    ST r1, r0, V_MBASE
    LD r2, r1, 2
    ST r2, r0, V_K0
    LD r3, r1, 3
    ADD r2, r3
    ST r2, r0, V_K1
    CALL eval_rango
    POP lr
    RET

eval_rango:                     ; ejemplos V_K0 .. V_K1-1 de la misión V_MBASE -> r1 = aptitud
    PUSH lr                     ; cada ejemplo: nin entradas (canales c0..), y después la salida esperada
    LI r3, 0
    ST r3, r0, V_ERRT
    ST r3, r0, V_ERRC
    LD r1, r0, V_K0
    ST r1, r0, V_K
er_lazo:
    LD r1, r0, V_K
    LD r2, r0, V_K1
    SLT r1, r2
    JZ r1, er_fin
    LI r3, 0
    LI r4, 8
er_clr:
    ST r3, r4, CH-1
    ADDI r4, -1
    JNZ r4, er_clr
    LD r1, r0, V_MBASE
    LD r2, r1, 1                ; nin
    ADDI r2, 1                  ; paso entre ejemplos = nin + 1
    LD r3, r0, V_K
    MUL r3, r2
    ADD r1, r3
    ADDI r1, 4
    ST r1, r0, V_EP            ; dirección del ejemplo
    LD r2, r0, V_MBASE
    LD r2, r2, 1                ; r2 = nin
    LI r3, 0
er_c:
    MOV r4, r3
    SLT r4, r2
    JZ r4, er_cf
    LD r5, r0, V_EP
    ADD r5, r3
    LD r5, r5, 0
    ST r5, r3, CH               ; canal i = entrada i
    ADDI r3, 1
    JMP er_c
er_cf:
    LD r5, r0, V_EP
    ADD r5, r2
    LD r5, r5, 0
    ST r5, r0, V_Y
    CALL correr_cadena
    LD r1, r0, CH+7
    LD r2, r0, V_Y
    SUB r1, r2                  ; d = salida - esperado
    ST r1, r0, V_DD
    LD r4, r0, V_K
    LD r3, r0, V_K0
    SUB r4, r3
    JNZ r4, er_n0
    ST r1, r0, V_D0             ; referencia de desfase: primer ejemplo del rango
er_n0:
    MOV r3, r1
    CALL absdif
    LD r2, r0, V_ERRT
    ADD r2, r1
    ST r2, r0, V_ERRT
    LD r3, r0, V_DD
    LD r4, r0, V_D0
    SUB r3, r4
    CALL absdif
    LD r2, r0, V_ERRC
    ADD r2, r1
    ST r2, r0, V_ERRC
.ifnot MODO
    LD r2, r0, V_ELIM
    JZ r2, er_nl
    LD r1, r0, V_ERRC
    MULI r1, 3
    LD r3, r0, V_ERRT
    ADD r1, r3
    LD r2, r0, V_ELIM
    SLT r1, r2                  ; error parcial < cota
    JZ r1, er_fin               ; ya no puede entrar al top: se devuelve el parcial (>= cota)
er_nl:
.endif
    LD r1, r0, V_K
    ADDI r1, 1
    ST r1, r0, V_K
    JMP er_lazo
er_fin:
    LD r1, r0, V_ERRC
    MULI r1, 3
    LD r2, r0, V_ERRT
    ADD r1, r2
    POP lr
    RET

absdif:                         ; r3 = d (con signo, 32 bits) -> r1 = |d| recortado a 65535
    LI r5, 0
    SUB r5, r3
    MOV r6, r3
    SLT r6, r5
    JNZ r6, ab_p
    MOV r3, r5
ab_p:
    MOV r4, r3
    SHRI r4, 16
    JZ r4, ab_ok
    LI r3, 65535
ab_ok:
    MOV r1, r3
    RET

correr_cadena:                  ; ejecuta los módulos activos en orden de slot
    PUSH lr
    LI r8, 0
cc_l:
    MOV r1, r8
    SLTI r1, NSLOT
    JZ r1, cc_f
    LD r2, r8, P_EST
    JZ r2, cc_n
    MOV r3, r8
    SHLI r3, 4
    ADDI r3, P_MODS
    CALLR r3                    ; código ya verificado: solo toca r1..r7
cc_n:
    ADDI r8, 1
    JMP cc_l
cc_f:
    POP lr
    RET

; =====================================================================
;  PROPONENTE: inventa o retoca módulos (plantilla de 5 instrucciones)
;     LD  r1, c<src>        ; entrada
;     LI  r2, k   |  LD r2, c<src2>   ; operando
;     <OP> r1, r2           ; ADD SUB MUL XOR AND OR SHL SHR MOD
;     ST  r1, c<dst>        ; salida
;     RET
; =====================================================================
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
proponer:
    PUSH lr
    LI r1, 0
    ST r1, r0, V_DOS
    LI r3, NSLOT
    CALL rand_n
    ST r1, r0, V_SLOT
    CALL elegir_tipo
    MOV r2, r1
    SEQI r2, 12
    JZ r2, pr_gok
    LD r2, r0, P_SINMEJ         ; operador caro: solo si los movimientos simples dejaron de dar récords
    SLTI r2, GATE12
    JZ r2, pr_gok
    CALL elegir_tipo            ; aún no toca: se sortea otro tipo (un solo reintento)
    MOV r2, r1
    SEQI r2, 12
    JZ r2, pr_gok
    LI r1, 0
pr_gok:
    LD r2, r0, V_SLOT
    LD r4, r2, P_EST
    JZ r4, pr_vacio
    LD r4, r2, P_NC
    SEQI r4, 13
    JNZ r4, pr_op
    LD r4, r2, P_NC
    SEQI r4, 9
    JNZ r4, pr_op
    LD r4, r2, P_NC
    SEQI r4, 12
    JNZ r4, pr_op
    LD r4, r2, P_NC
    SEQI r4, 10
    JZ r4, pr_cad
    MOV r3, r1                  ; el slot tiene un BUCLE: sirven crear (0), quitar (7),
    SEQI r3, 0                  ; extender (8), bucle nuevo (9) y retocar el bucle (10)
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 7
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 8
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 9
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 11
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 12
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 13
    JNZ r3, pr_tipo
    LI r1, 10
    JMP pr_tipo
pr_cad:
    LD r4, r2, P_NC
    SEQI r4, 8
    JZ r4, pr_cad5
    MOV r3, r1                  ; el slot tiene un SELECTOR: sirven 0, 7, 8, 9, 11, 12, 13 y 14
    SEQI r3, 0
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 7
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 8
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 9
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 11
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 12
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 13
    JNZ r3, pr_tipo
    LI r1, 14
    JMP pr_tipo
pr_cad5:                        ; el slot tiene una CADENA: los retoques de bucle (10) y de selector (14) no aplican
    MOV r3, r1
    SEQI r3, 10
    JNZ r3, pr_c5a
    MOV r3, r1
    SEQI r3, 14
    JZ r3, pr_tipo
pr_c5a:
    LI r1, 1
    JMP pr_tipo
pr_op:                          ; ACUMULADOR o BUCLE FILTRADO: no tienen retoques propios; sirven 0, 7, 8, 9, 11, 12 y 13
    MOV r3, r1
    SEQI r3, 0
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 7
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 8
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 9
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 11
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 12
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 13
    JNZ r3, pr_tipo
    LI r1, 0
    JMP pr_tipo
pr_vacio:                       ; slot vacío: solo crear (0), extender (8) o bucle nuevo (9)
    MOV r3, r1
    SEQI r3, 8
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 9
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 11
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 12
    JNZ r3, pr_tipo
    MOV r3, r1
    SEQI r3, 13
    JNZ r3, pr_tipo
    LI r1, 0
pr_tipo:
    ST r1, r0, V_KIND
    JNZ r1, pr_no0
    CALL modulo_fresco
    JMP pr_fin
pr_no0:
    MOV r2, r1
    SEQI r2, 12
    JZ r2, pr_n12
    CALL lib_combinar           ; propuesta doble: pieza + módulo que la combina con c7
    JMP pr_fin
pr_n12:
    MOV r2, r1
    SEQI r2, 11
    JZ r2, pr_n11
    CALL lib_proponer           ; pieza de la biblioteca (sigue pasando por el verificador)
    JMP pr_fin
pr_n11:
    MOV r2, r1
    SEQI r2, 13
    JZ r2, pr_n13
    CALL slot_libre             ; selector nuevo
    ST r1, r0, V_SLOT
    CALL modulo_selector
    JMP pr_fin
pr_n13:
    MOV r2, r1
    SEQI r2, 9
    JZ r2, pr_n9
    CALL slot_libre             ; módulo de bucle nuevo
    ST r1, r0, V_SLOT
    CALL modulo_bucle
    JMP pr_fin
pr_n9:
    MOV r2, r1
    SEQI r2, 8
    JZ r2, pr_mut
    CALL slot_libre             ; extender la cadena: módulo nuevo sobre la salida (c7 -> c7)
    ST r1, r0, V_SLOT
    CALL modulo_fresco
    LD r1, r0, PRO_W
    LI r2, CH+7
    CALL w_setimm
    ST r1, r0, PRO_W
    LD r1, r0, PRO_W+3
    LI r2, CH+7
    CALL w_setimm
    ST r1, r0, PRO_W+3
    JMP pr_fin
pr_mut:
    LD r1, r0, V_SLOT
    LD r3, r1, P_NC             ; se copia el módulo actual (5 palabras si es cadena, 10 si es bucle)
    ST r3, r0, PRO_N
    SHLI r1, 4
    ADDI r1, P_MODS
    LI r2, PRO_W
    CALL copiar
    LD r1, r0, V_KIND
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, k1
    MOV r2, r1
    SEQI r2, 2
    JNZ r2, k2
    MOV r2, r1
    SEQI r2, 3
    JNZ r2, k3
    MOV r2, r1
    SEQI r2, 4
    JNZ r2, k4
    MOV r2, r1
    SEQI r2, 5
    JNZ r2, k5
    MOV r2, r1
    SEQI r2, 7
    JNZ r2, pr_fin
    MOV r2, r1
    SEQI r2, 10
    JNZ r2, k10
    MOV r2, r1
    SEQI r2, 14
    JNZ r2, k14
    JMP k6
k1:                             ; ajustar la constante (±3) o cambiar el canal del operando
    LD r1, r0, PRO_W+1
    SHRI r1, 24
    SEQI r1, OP_LI
    JZ r1, k1_ch
    LI r3, 7
    CALL rand_n
    ADDI r1, -3
    LD r2, r0, PRO_W+1
    ANDI r2, 65535
    ADD r2, r1
    LD r1, r0, PRO_W+1
    CALL w_setimm
    ST r1, r0, PRO_W+1
    JMP pr_fin
k1_ch:
    LI r3, 8
    CALL rand_n
    ADDI r1, CH
    MOV r2, r1
    LD r1, r0, PRO_W+1
    CALL w_setimm
    ST r1, r0, PRO_W+1
    JMP pr_fin
k2:                             ; cambiar la operación
    CALL elegir_op
    MOV r2, r1
    LD r1, r0, PRO_W+2
    CALL w_setop
    ST r1, r0, PRO_W+2
    JMP pr_fin
k3:                             ; cambiar el canal de origen
    LI r3, 8
    CALL rand_n
    ADDI r1, CH
    MOV r2, r1
    LD r1, r0, PRO_W
    CALL w_setimm
    ST r1, r0, PRO_W
    JMP pr_fin
k4:                             ; cambiar el canal de destino
    LI r3, 7
    CALL rand_n
    ADDI r1, CH+1
    MOV r2, r1
    LD r1, r0, PRO_W+3
    CALL w_setimm
    ST r1, r0, PRO_W+3
    JMP pr_fin
k5:                             ; alternar operando constante <-> canal
    LD r1, r0, PRO_W+1
    SHRI r1, 24
    SEQI r1, OP_LI
    JZ r1, k5_c
    LI r3, 8
    CALL rand_n
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    JMP k5_w
k5_c:
    LI r3, 16
    CALL rand_n
    ADDI r1, 1
    MOV r4, r1
    LI r1, OP_LI
k5_w:
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    JMP pr_fin
k6:                             ; constante nueva
    LI r3, 32
    CALL rand_n
    ADDI r1, 1
    MOV r4, r1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
pr_fin:
    LD r1, r0, V_KIND
    LD r2, r1, P_INT
    ADDI r2, 1
    ST r2, r1, P_INT
    POP lr
    RET

; ---- módulo de BUCLE (10 palabras):
;      0  acumulador inicial   LI r1,k | LD r1,c
;      1  operando             LI r2,k | LD r2,c
;      2  contador             LD r3,c | LI r3,N
;      3  ANDI r3, 7           <- la cota que exige el verificador
;      4  JZ   r3, salida      <- guarda
;      5  <OP> r1, r2|r3       <- cuerpo: opera con el operando o con el contador
;      6  ADDI r3, -1
;      7  JNZ  r3, 5
;      8  ST   r1, c<dst>
;      9  RET
modulo_bucle:
    PUSH lr
    LI r1, 10
    ST r1, r0, PRO_N
    CALL b_init
    ST r1, r0, PRO_W
    CALL b_opd
    ST r1, r0, PRO_W+1
    CALL b_cnt
    ST r1, r0, PRO_W+2
    CALL b_oper
    ST r1, r0, PRO_W+5
    CALL b_dst
    ST r1, r0, PRO_W+8
    LI r1, OP_ANDI
    LI r2, 3
    LI r3, 0
    LI r4, 7
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 3
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, OP_ADDI
    LI r2, 3
    LI r3, 0
    LI r4, 65535
    CALL armar
    ST r1, r0, PRO_W+6
    LI r1, OP_JNZ
    LI r2, 3
    LI r3, 0
    LI r4, 65533
    CALL armar
    ST r1, r0, PRO_W+7
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+9
    POP lr
    RET

b_init:                         ; r1 = palabra 0: acumulador inicial (30% cero, 30% uno, 20% 2..4, 20% canal)
    PUSH lr
    LI r3, 10
    CALL rand_n
    MOV r5, r1
    SLTI r5, 3
    JZ r5, bi_a
    LI r4, 0
    LI r1, OP_LI
    JMP bi_w
bi_a:
    MOV r5, r1
    SLTI r5, 6
    JZ r5, bi_b
    LI r4, 1
    LI r1, OP_LI
    JMP bi_w
bi_b:
    SLTI r1, 8
    JZ r1, bi_ch
    LI r3, 3
    CALL rand_n
    ADDI r1, 2
    MOV r4, r1
    LI r1, OP_LI
    JMP bi_w
bi_ch:
    LI r3, 8
    CALL rand_n
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
bi_w:
    LI r2, 1
    LI r3, 0
    CALL armar
    POP lr
    RET
b_opd:                          ; r1 = palabra 1: operando (50% constante, 25% c0, 25% otro canal)
    PUSH lr
    LI r3, 2
    CALL rand_n
    JZ r1, bo_k
    LI r3, 2
    CALL rand_n
    JZ r1, bo_c0
    LI r3, 8
    CALL rand_n
    JMP bo_c
bo_c0:
    CALL rand_in
bo_c:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    JMP bo_w
bo_k:
    LI r3, 9
    CALL rand_n
    ADDI r1, 1
    MOV r4, r1
    LI r1, OP_LI
bo_w:
    LI r2, 2
    LI r3, 0
    CALL armar
    POP lr
    RET
b_cnt:                          ; r1 = palabra 2: cuántas vueltas (80% leerlo de c0, 20% fijo)
    PUSH lr
    LI r3, 5
    CALL rand_n
    JZ r1, bc_k
    LI r4, CH
    LI r1, OP_LD
    JMP bc_w
bc_k:
    LI r3, 7
    CALL rand_n
    ADDI r1, 1
    MOV r4, r1
    LI r1, OP_LI
bc_w:
    LI r2, 3
    LI r3, 0
    CALL armar
    POP lr
    RET
b_oper:                         ; r1 = palabra 5: operación del cuerpo y con qué opera (r2 o r3)
    PUSH lr
    LI r3, 2
    CALL rand_n
    ADDI r1, 2
    ST r1, r0, V_TMP
    CALL elegir_op
    LI r2, 1
    LD r3, r0, V_TMP
    LI r4, 0
    CALL armar
    POP lr
    RET
b_dst:                          ; r1 = palabra 8: destino (70% c7)
    PUSH lr
    LI r3, 10
    CALL rand_n
    MOV r5, r1
    SLTI r5, 7
    JZ r5, bd_r
    LI r1, 7
    JMP bd_w
bd_r:
    LI r3, 7
    CALL rand_n
    ADDI r1, 1
bd_w:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    CALL armar
    POP lr
    RET

k10:                            ; retocar un bucle: se cambia una de sus 6 partes
    LI r3, 6
    CALL rand_n
    MOV r2, r1
    SEQI r2, 0
    JNZ r2, k10_0
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, k10_1
    MOV r2, r1
    SEQI r2, 2
    JNZ r2, k10_2
    MOV r2, r1
    SEQI r2, 3
    JNZ r2, k10_3
    MOV r2, r1
    SEQI r2, 4
    JNZ r2, k10_4
    CALL b_dst
    ST r1, r0, PRO_W+8
    JMP pr_fin
k10_0:
    CALL b_init
    ST r1, r0, PRO_W
    JMP pr_fin
k10_1:
    CALL b_opd
    ST r1, r0, PRO_W+1
    JMP pr_fin
k10_2:
    CALL b_cnt
    ST r1, r0, PRO_W+2
    JMP pr_fin
k10_3:                          ; otra operación en el cuerpo
    CALL elegir_op
    MOV r2, r1
    LD r1, r0, PRO_W+5
    CALL w_setop
    ST r1, r0, PRO_W+5
    JMP pr_fin
k10_4:                          ; el cuerpo opera con el contador <-> con el operando
    LD r1, r0, PRO_W+5
    LI r2, 1
    SHLI r2, 16
    XOR r1, r2
    ST r1, r0, PRO_W+5
    JMP pr_fin

rand_in:                        ; r1 = una de las entradas de la misión actual (0 .. nin-1)
    PUSH lr
    CALL base_mision
    LD r3, r1, 1
    LI r2, MODO
    JZ r2, ri_n
    LI r3, 5                    ; modo interactivo: el campo 1 del descriptor no es 'nin' (es la espera del semáforo)
ri_n:
    CALL rand_n
    POP lr
    RET

elegir_op:                      ; r1 = operación: 75% una de las 9 clásicas, 25% DIV / SLT / SEQ
    PUSH lr
    LI r3, 4
    CALL rand_n
    JZ r1, eo_n
    LI r3, 9
    CALL rand_n
    LD r1, r1, ALUOPS
    POP lr
    RET
eo_n:
    LI r3, 3
    CALL rand_n
    ADDI r1, 9
    LD r1, r1, ALUOPS
    POP lr
    RET

; ---- módulo SELECTOR (8 palabras): elige entre dos canales  (máximo o mínimo)
;      0 LD r1,cA   1 LD r2,cB   2 MOV r3,r1|r2   3 SLT r3,r2|r1   4 JZ r3,+1   5 MOV r1,r2   6 ST r1,cD   7 RET
;      con (r1,r2) da máx(A,B);  con (r2,r1) da mín(A,B)
modulo_selector:
    PUSH lr
    LI r1, 8
    ST r1, r0, PRO_N
    CALL b_selA
    ST r1, r0, PRO_W
    CALL b_selB
    ST r1, r0, PRO_W+1
    LI r3, 2
    CALL rand_n
    ST r1, r0, V_TMP            ; 0 = máximo, 1 = mínimo
    LI r1, OP_MOV
    LI r2, 3
    LD r3, r0, V_TMP
    ADDI r3, 1
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LD r5, r0, V_TMP
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    SUB r3, r5
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+5
    CALL b_dst
    ST r1, r0, PRO_W+6
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+7
    POP lr
    RET
b_selA:                         ; r1 = palabra  LD r1, cA   (40% la salida actual c7)
    PUSH lr
    LI r3, 5
    CALL rand_n
    MOV r5, r1
    SLTI r5, 2
    JZ r5, bsa_r
    LI r1, 7
    JMP bsa_w
bsa_r:
    LI r3, 8
    CALL rand_n
bsa_w:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    POP lr
    RET
b_selB:                         ; r1 = palabra  LD r2, cB   (60% una entrada de la misión)
    PUSH lr
    LI r3, 5
    CALL rand_n
    MOV r5, r1
    SLTI r5, 3
    JZ r5, bsb_r
    CALL rand_in
    JMP bsb_w
bsb_r:
    LI r3, 8
    CALL rand_n
bsb_w:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL armar
    POP lr
    RET
k14:                            ; retocar un selector: origen A, origen B, destino, o máximo <-> mínimo
    LI r3, 4
    CALL rand_n
    MOV r2, r1
    SEQI r2, 0
    JNZ r2, k14_0
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, k14_1
    MOV r2, r1
    SEQI r2, 2
    JNZ r2, k14_2
    LD r1, r0, PRO_W+2
    LI r2, 3
    SHLI r2, 16
    XOR r1, r2
    ST r1, r0, PRO_W+2
    LD r1, r0, PRO_W+3
    XOR r1, r2
    ST r1, r0, PRO_W+3
    JMP pr_fin
k14_0:
    CALL b_selA
    ST r1, r0, PRO_W
    JMP pr_fin
k14_1:
    CALL b_selB
    ST r1, r0, PRO_W+1
    JMP pr_fin
k14_2:
    CALL b_dst
    ST r1, r0, PRO_W+6
    JMP pr_fin
.endif                          ; tk45: fin de lo que el modo teclado no usa

; =====================================================================
;  CONSTRUCCIÓN VORAZ: de a un módulo, la MEJOR extensión (búsqueda exhaustiva)
; =====================================================================
src_canal:                      ; r1 = fuente (0 = salida c7, k = entrada k-1) -> r1 = número de canal
    JZ r1, sc_7
    ADDI r1, -1
    RET
sc_7:
    LI r1, 7
    RET

es_multi:                       ; r1 = 1 si la misión actual es un acertijo (tarea compositiva)
    LI r1, MODO
    JZ r1, em_n
    LI r1, 1                    ; modo interactivo: siempre se intenta la construcción dirigida
    RET
em_n:
    LD r1, r0, P_MIS
    SLTI r1, MIS_VORAZ
    SEQI r1, 0
    RET

voraz_multi:                    ; varios intentos de construcción voraz desde cero; deja instalada la mejor cadena
    PUSH lr
    LI r1, MODO
    JZ r1, vm_n
    CALL buscar_memoria2        ; modo interactivo: UN solo buscador para todas las misiones (no mira qué misión es)
    POP lr
    RET
vm_n:                           ; Ronda 1: familias clásicas (cadenas y selectores) y búsqueda de pares.
    LIW r1, 0x7FFFFFFF         ; Ronda 2 (solo si no alcanzó): además acumuladores y bucles filtrados.
    ST r1, r0, V_VBEST
    LI r1, 0
    ST r1, r0, V_PLANT
    CALL voraz_ronda
vm_f:
    LI r1, BESTG
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LD r1, r0, V_VBEST
    JZ r1, vm_g                 ; ya resuelve (y generaliza)
    LI r2, 0
    LI r3, NSLOT
vm_e:
    ADDI r3, -1
    ST r2, r3, P_EST
    JNZ r3, vm_e                ; se prueban los pares desde la cadena vacía (la voraz queda de respaldo en BESTG)
    CALL buscar_pares           ; mira dos pasos adelante: TODOS los pares de módulos
    CALL evaluar
    JZ r1, vm_g                 ; un par lo resuelve (y ya pasó la prueba)
    LI r1, PLANTILLAS
    JZ r1, vm_r                 ; plantillas desactivadas
    LI r1, 1
    ST r1, r0, V_PLANT
    CALL voraz_ronda            ; ronda 2: con acumuladores y bucles filtrados
    LI r1, 0
    ST r1, r0, V_PLANT
vm_r:
    LI r1, BESTG
    LI r2, P_EST
    LI r3, 160
    CALL copiar                 ; queda instalada la mejor cadena de las rondas
vm_g:
    POP lr
    RET

voraz_ronda:                    ; GREEDY_TRIES intentos desde cero; si alguno mejora, actualiza V_VBEST y BESTG
    PUSH lr
    LI r1, 0
    ST r1, r0, V_VI
vr_l:
    LI r2, 0
    LI r3, NSLOT
vr_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    JNZ r3, vr_c
    CALL construir_voraz
    CALL evaluar
    JNZ r1, vr_ok
    CALL validar_prueba         ; entrenamiento perfecto: ¿generaliza o memorizó?
    JNZ r1, vr_n                ; memorizó: este intento no sirve
    LI r1, 0
vr_ok:
    LD r2, r0, V_VBEST
    MOV r3, r1
    SLT r3, r2
    JZ r3, vr_n
    ST r1, r0, V_VBEST
    LI r1, P_EST
    LI r2, BESTG
    LI r3, 160
    CALL copiar
    LD r1, r0, V_VBEST
    JZ r1, vr_f                 ; error 0: no hace falta seguir
vr_n:
    LD r1, r0, V_VI
    ADDI r1, 1
    ST r1, r0, V_VI
    SLTI r1, GREEDY_TRIES
    JNZ r1, vr_l
vr_f:
    POP lr
    RET

evaluar_n:                      ; r1 = n -> aptitud sobre los primeros n ejemplos de entrenamiento (descarte rápido)
    PUSH lr
    ST r1, r0, V_QN
    CALL base_mision
    ST r1, r0, V_MBASE
    LI r2, 0
    ST r2, r0, V_K0
    LD r2, r0, V_QN
    ST r2, r0, V_K1
    CALL eval_rango
    POP lr
    RET

pares_prep:                     ; arma y verifica los 132 posibles segundos pasos  c7 OP operando -> c7
    PUSH lr
    LI r1, 0
    ST r1, r0, V_PJ2
pp_l:
    LD r1, r0, V_PJ2
    MOV r2, r1
    MODI r2, 12
    ST r2, r0, V_EP2
    DIVI r1, 12
    ST r1, r0, V_EO
    LI r1, 0
    ST r1, r0, V_ES
    CALL cand_cadena
    LI r1, PRO_W
    LI r2, 5
    CALL verificar
    ST r1, r0, V_ETMP
    LD r3, r0, V_PJ2
    SHLI r3, 3
    ADDI r3, SEC2
    LD r5, r0, V_ETMP
    SEQI r5, 0
    ST r5, r3, 5                ; palabra 5 = 1 si el verificador lo aceptó
.if TECLADO
    LD r1, r0, TK_KM
    JNZ r1, ppk_x
    LD r1, r0, V_EO             ; operando de este segundo paso
    MOV r2, r1
    SLTI r2, 11
    JNZ r2, ppk_x
    SLTI r1, 23
    JZ r1, ppk_x
    ST r0, r3, 5                ; constantes 4..15: no valen en la primera búsqueda
ppk_x:
.endif
    MOV r2, r3
    LI r1, PRO_W
    LI r3, 5
    CALL copiar
    LD r1, r0, V_PJ2
    ADDI r1, 1
    ST r1, r0, V_PJ2
    SLTI r1, NSEG
    JNZ r1, pp_l
    POP lr
    RET

.ifnot MODO
pares_prep_sel:                 ; arma y verifica los selectores  max/min(c7, entrada k)  como segundos pasos (solo las entradas que existen)
    PUSH lr
    LI r1, 0
    ST r1, r0, V_PJ2
pps_l:
    LD r1, r0, V_PJ2
    MOV r2, r1
    MODI r2, 2
    ST r2, r0, V_EP2
    DIVI r1, 2
    ADDI r1, 1
    ST r1, r0, V_EO
    LI r1, 0
    ST r1, r0, V_ES
    CALL cand_selector
    LI r1, PRO_W
    LI r2, 8
    CALL verificar
    ST r1, r0, V_ETMP
    LD r3, r0, V_PJ2
    SHLI r3, 4
    ADDI r3, SEC3
    LD r5, r0, V_ETMP
    SEQI r5, 0
    LD r1, r0, V_EO
    LD r2, r0, V_EN
    SLT r1, r2                  ; la entrada k debe existir (k < nin + 1)
    AND r5, r1
    ST r5, r3, 15
    MOV r2, r3
    LI r1, PRO_W
    LI r3, 8
    CALL copiar
    LD r1, r0, V_PJ2
    ADDI r1, 1
    ST r1, r0, V_PJ2
    SLTI r1, NSEL
    JNZ r1, pps_l
    POP lr
    RET

.endif
buscar_pares:                   ; ¿existen A y B (en ese orden) que juntos resuelvan TODO el entrenamiento?
    PUSH lr                     ; Exhaustivo, con descarte rápido: cada par se prueba en 1 ejemplo, luego 3, luego todos.
    CALL slot_libre
    ST r1, r0, V_PA
    LD r2, r1, P_EST
    JNZ r2, bpr_f               ; no hay lugar
    ADDI r1, 1
bpr_s:
    MOV r2, r1
    SLTI r2, NSLOT
    JZ r2, bpr_f
    LD r2, r1, P_EST
    JZ r2, bpr_b
    ADDI r1, 1
    JMP bpr_s
bpr_b:
    ST r1, r0, V_PB
    LD r2, r0, P_PARTRY
    ADDI r2, 1
    ST r2, r0, P_PARTRY
    CALL pares_prep
    CALL base_mision
    LD r2, r1, 1
    ADDI r2, 1
    ST r2, r0, V_EN
.ifnot MODO
    CALL pares_prep_sel
.endif
    LI r1, 15
    ST r1, r0, V_KIND
    LI r1, 0
    ST r1, r0, V_DOS
    ST r1, r0, V_ES
.if TECLADO
    ST r1, r0, TK_ASEL         ; primera pasada: A es una cadena
.endif
bp_s:
    LI r1, 0
    ST r1, r0, V_EO
bp_o:
    LI r1, 0
    ST r1, r0, V_EP2
bp_p:
.if TECLADO
    CALL tk_reloj               ; tk47: (buscar_pares no pasa por mejor_extension)
    JNZ r1, bpr_f
.endif
    LD r1, r0, V_PA
    ST r1, r0, V_SLOT
.if TECLADO
    LD r1, r0, TK_ASEL
    JZ r1, bp_pc
    SEQI r1, 2
    JNZ r1, bp_pm
    LD r1, r0, V_EP2
    SLTI r1, 2
    JZ r1, bp_nx                ; segunda pasada: A es un selector máx/mín (2 orientaciones)
    CALL cand_selector
    JMP bp_pa
bp_pm:                          ; tercera pasada: A combina TODAS las entradas con una pieza binaria (suma, producto...): a+b+c
    LD r1, r0, V_ES
    JNZ r1, bp_nx
    LD r1, r0, V_EO
    JNZ r1, bp_nx
    LD r1, r0, V_EP2
    SHRI r1, 1
    ST r1, r0, RV_O
    CALL rl_cls
    ANDI r1, 2
    JZ r1, bp_nx                ; la pieza no es binaria de 1 slot
    LD r1, r0, V_EP2
    ANDI r1, 1
    ST r1, r0, RV_M
    LI r1, RL_N
    ST r1, r0, RV_F             ; f = identidad
    LD r1, r0, V_EN
    ADDI r1, -1
    ST r1, r0, RV_N
    CALL cand_mapred
    JMP bp_pa
bp_pc:
.endif
    CALL cand_cadena            ; primer paso A
bp_pa:
    CALL aplicar                ; con verificación
    JNZ r1, bp_nx
    LI r1, 0
    ST r1, r0, V_PJ2
.if MODO
bp_j:
    LD r3, r0, V_PJ2
    SHLI r3, 3
    ADDI r3, SEC2
    LD r1, r3, 5
    JZ r1, bp_jn
    LD r2, r0, V_PB
    SHLI r2, 4
    ADDI r2, P_MODS
    MOV r1, r3
    LI r3, 5
    CALL copiar                 ; segundo paso B -> su slot
    LD r2, r0, V_PB
    LI r1, 1
    ST r1, r2, P_EST
    LI r1, 5
    ST r1, r2, P_NC
.else
bp_j:
    LD r3, r0, V_PJ2
    MOV r1, r3
    SLTI r1, NSEG
    JZ r1, bp_jsel
    SHLI r3, 3
    ADDI r3, SEC2
    LD r1, r3, 5
    LI r4, 5
    JMP bp_jgo
bp_jsel:
    ADDI r3, 0-NSEG             ; los últimos NSEL segundos pasos son selectores
    SHLI r3, 4
    ADDI r3, SEC3
    LD r1, r3, 15
    LI r4, 8
bp_jgo:
    JZ r1, bp_jn
    ST r4, r0, V_PNC
    LD r2, r0, V_PB
    SHLI r2, 4
    ADDI r2, P_MODS
    MOV r1, r3
    MOV r3, r4
    CALL copiar                 ; segundo paso B -> su slot
    LD r2, r0, V_PB
    LI r1, 1
    ST r1, r2, P_EST
    LD r1, r0, V_PNC
    ST r1, r2, P_NC
.endif
    LI r1, 1
    CALL evaluar_n
    JNZ r1, bp_jn               ; falla en el primer ejemplo: descartado
    LI r1, 3
    CALL evaluar_n
    JNZ r1, bp_jn
    CALL evaluar
    JNZ r1, bp_jn
    CALL validar_prueba         ; con objetivos de 0/1 y pocos ejemplos hay pares que encajan por casualidad:
    JNZ r1, bp_jn               ; si no pasa la prueba, es memorización y se sigue buscando
    LD r2, r0, P_PARES          ; ¡encontrado! A y B quedan instalados
    ADDI r2, 1
    ST r2, r0, P_PARES
    POP lr
    RET
bp_jn:
    LD r1, r0, V_PJ2
    ADDI r1, 1
    ST r1, r0, V_PJ2

.if MODO
    SLTI r1, NSEG
.else
    SLTI r1, NSEGT
.endif
    JNZ r1, bp_j
    LD r2, r0, V_PB
    LI r1, 0
    ST r1, r2, P_EST            ; se apaga B
    CALL revertir               ; y se deshace A
bp_nx:
    LD r1, r0, V_EP2
    ADDI r1, 1
    ST r1, r0, V_EP2
.if TECLADO
    LD r2, r0, TK_ASEL
    SEQI r2, 2
    JZ r2, bp_l12
    SLTI r1, 36               ; tercera pasada: pieza (0..RL_N-1) x orientación
    JMP bp_lc
bp_l12:
    SLTI r1, 12
bp_lc:
.else
    SLTI r1, 12
.endif
    JNZ r1, bp_p
.if TECLADO
    LD r1, r0, V_EO
    ADDI r1, 1
    MOV r2, r1
    SEQI r2, 11
    JZ r2, bpk_n
    LD r2, r0, TK_KM
    JNZ r2, bpk_n
    LI r1, 23                   ; primera búsqueda: solo constantes 0..3
bpk_n:
    ST r1, r0, V_EO
    SLTI r1, 23                 ; A: canales 0..6 y constantes 0..15 (c7 vale 0 en el slot 0)
    JNZ r1, bp_o
.else
    LD r1, r0, V_EO
    ADDI r1, 1
    ST r1, r0, V_EO
    SLTI r1, 11
    JNZ r1, bp_o
.endif
    LD r1, r0, V_ES
    ADDI r1, 1
    ST r1, r0, V_ES
    LD r2, r0, V_EN
    SLT r1, r2
    JNZ r1, bp_s
.if TECLADO
    LD r1, r0, TK_ASEL
    MOV r2, r1
    SEQI r2, 2
    JNZ r2, bpr_f
    ADDI r1, 1                  ; sin par: se repite con A selector (máx/mín) y luego con A = combinar todas las entradas
    ST r1, r0, TK_ASEL
    LI r1, 0
    ST r1, r0, V_ES
    JMP bp_s
.endif
bpr_f:
    POP lr
    RET

.if MODO
evaluar_int_rango:              ; r1 = primer episodio, r2 = último+1 (de entrenamiento) -> r1 = suma de distancias finales
    PUSH lr
    ST r1, r0, V_K0
    ST r2, r0, V_K1
    CALL base_mision
    ST r1, r0, V_MBASE
    LD r2, r0, V_K0
    ST r2, r0, V_IE
    LD r2, r0, V_K1
    ST r2, r0, V_IE1
    JMP ei_go

; =====================================================================
;  BÚSQUEDA CON MEMORIA GENERAL (misión de la puerta)
;  Cadena de 4 módulos en este orden:  slot 0  c5 = regla(entradas, memoria)
;                                       slot 1  c5 = máscara(c5, ...)      (opcional)
;                                       slot 2  c7 = acción(entradas, c5)
;                                       slot 3  c6 = actualizador de la memoria (de una lista de formas posibles)
;  El sistema decide solo QUÉ recordar: distancia anterior, bandera por OR, etc.
; =====================================================================
mem_tabla2:                     ; r1 = lista de especificaciones, r2 = cantidad, r3 = tabla destino
    PUSH lr
    ST r1, r0, VM_P
    ST r2, r0, VM_N
    ST r3, r0, VM_B
    LI r1, 0
    ST r1, r0, VM_I
mt2_l:
    LD r5, r0, VM_I
    SHLI r5, 2
    LD r1, r0, VM_P
    ADD r5, r1
    LD r4, r5, 0
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W
    LD r5, r0, VM_I
    SHLI r5, 2
    LD r1, r0, VM_P
    ADD r5, r1
    LD r4, r5, 2
    MOV r6, r4
    SLTI r6, 100
    JZ r6, mt2_k
    ADDI r4, CH
    LI r1, OP_LD
    JMP mt2_w
mt2_k:
    ADDI r4, -100               ; operando >= 100: constante (valor - 100)
    LI r1, OP_LI
mt2_w:
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LD r5, r0, VM_I
    SHLI r5, 2
    LD r1, r0, VM_P
    ADD r5, r1
    LD r1, r5, 1
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LD r5, r0, VM_I
    SHLI r5, 2
    LD r1, r0, VM_P
    ADD r5, r1
    LD r4, r5, 3
    ADDI r4, CH
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, PRO_W
    LI r2, 5
    CALL verificar
    ST r1, r0, V_ETMP
    LD r3, r0, VM_I
    SHLI r3, 3
    LD r4, r0, VM_B
    ADD r3, r4
    LD r5, r0, V_ETMP
    SEQI r5, 0
    ST r5, r3, 5
    MOV r2, r3
    LI r1, PRO_W
    LI r3, 5
    CALL copiar
    LD r1, r0, VM_I
    ADDI r1, 1
    ST r1, r0, VM_I
    LD r2, r0, VM_N
    SLT r1, r2
    JNZ r1, mt2_l
    POP lr
    RET

mem_tablas2:
    PUSH lr
    LI r1, MEM2_U
    LI r2, 7
    LI r3, M2_T4
    CALL mem_tabla2
    LI r1, MEM2_L1
    LI r2, 8
    LI r3, M2_T5
    CALL mem_tabla2
    LI r1, MEM2_L2
    LI r2, 1
    LI r3, M2_T6
    CALL mem_tabla2
    LI r1, MEM2_L3
    LI r2, 2
    LI r3, M2_T7
    CALL mem_tabla2
    LI r1, MEM2_L4
    LI r2, 1
    LI r3, M2_T8
    CALL mem_tabla2
    POP lr
    RET

inst_mod:                       ; r1 = dirección de la entrada de la tabla, r2 = slot -> instala (r1 = 0 si no está verificada)
    LD r3, r1, 5
    JZ r3, im_no
    PUSH lr
    MOV r4, r2
    ST r4, r0, V_TMP3
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r3, 5
    CALL copiar
    LD r2, r0, V_TMP3
    LI r1, 1
    ST r1, r2, P_EST
    LI r1, 5
    ST r1, r2, P_NC
    POP lr
    LI r1, 1
    RET
im_no:
    LI r1, 0
    RET

buscar_memoria2:                ; deja instalada la política (módulo condicional + actualizador) si una resuelve y generaliza
    PUSH lr
    LD r1, r0, P_MIS
    ADDI r1, 1
    LD r2, r0, VM_F
    SUB r2, r1
    JZ r2, bm2_x                ; ya falló antes para esta misión
    CALL buscar_cond
    JNZ r1, bm2_x
bm2_fail:
    LI r2, 0
    LI r3, NSLOT
bm2_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, bm2_c
    LI r1, str_nosol
    CALL puts                   ; la búsqueda exhaustiva no encontró nada: el sistema lo dice
    LD r1, r0, P_MIS
    CALL putn
    CALL putnl
    LD r1, r0, P_MIS
    ADDI r1, 1
    ST r1, r0, VM_F
bm2_x:
    POP lr
    RET

; =====================================================================
;  BÚSQUEDA CONDICIONAL  (reemplaza a las tablas por tarea)
;  Slot 0:  c7 = (cond1) ? A : [(cond2) ? B :] C     -- hasta 16 instrucciones, saltos hacia adelante
;  Slot 1:  c6 = actualizador de memoria (o nada)
;  Condiciones: cX, cA<cB, c6<k.  Valores: c0 c1 c2 c6, 0 1 2, !c1.
;  El módulo se arma con fragmentos (tabla) y se pasa por el verificador del kernel ANTES de ejecutarlo.
; =====================================================================
cw:                             ; r1=op r2=rd r3=rs r4=imm -> escribe la palabra en VC_PT y avanza
    PUSH lr
    CALL armar
    LD r5, r0, VC_PT
    ST r1, r5, 0
    ADDI r5, 1
    ST r5, r0, VC_PT
    POP lr
    RET
cent:                           ; r1 = largo -> abre la entrada actual (VC_E)
    LD r5, r0, VC_E
    ST r1, r5, 0
    ADDI r5, 1
    ST r5, r0, VC_PT
    RET
cend:
    LD r5, r0, VC_E
    ADDI r5, 4
    ST r5, r0, VC_E
    RET
emitw:                          ; r3 = palabra -> se agrega al módulo en construcción
    LD r5, r0, VC_PT
    ST r3, r5, 0
    ADDI r5, 1
    ST r5, r0, VC_PT
    RET
cpe:                            ; r1 = entrada de tabla -> copia sus palabras al módulo en construcción
    PUSH lr
    LD r3, r1, 0
    ST r3, r0, VC_Y
    ADDI r1, 1
    LD r2, r0, VC_PT
    CALL copiar
    LD r3, r0, VC_Y
    LD r5, r0, VC_PT
    ADD r5, r3
    ST r5, r0, VC_PT
    POP lr
    RET
ctl_ld:                         ; r4 = canal -> LD r1, c<canal>
    PUSH lr
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL cw
    POP lr
    RET
CSRC:   .word 0, 1, 2, 6
cond_tablas:
    PUSH lr
    LI r5, CT_B
    ST r5, r0, VC_E
    LI r1, 0
    ST r1, r0, VC_X
kt_1:                           ; cX
    LI r1, 1
    CALL cent
    LD r5, r0, VC_X
    LD r4, r5, CSRC
    CALL ctl_ld
    CALL cend
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 4
    JNZ r1, kt_1
    LI r1, 0
    ST r1, r0, VC_X
kt_2:                           ; cA < cB
    LI r1, 0
    ST r1, r0, VC_Y
kt_2b:
    LD r1, r0, VC_X
    LD r2, r0, VC_Y
    SUB r1, r2
    JZ r1, kt_2n
    LI r1, 3
    CALL cent
    LD r5, r0, VC_X
    LD r4, r5, CSRC
    CALL ctl_ld
    LD r5, r0, VC_Y
    LD r4, r5, CSRC
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL cw
    LI r1, OP_SLT
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL cw
    CALL cend
kt_2n:
    LD r1, r0, VC_Y
    ADDI r1, 1
    ST r1, r0, VC_Y
    SLTI r1, 4
    JNZ r1, kt_2b
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 4
    JNZ r1, kt_2
    LI r1, 1
    ST r1, r0, VC_X
kt_3:                           ; c6 < k
    LI r1, 2
    CALL cent
    LI r4, 6
    CALL ctl_ld
    LI r1, OP_SLTI
    LI r2, 1
    LI r3, 0
    LD r4, r0, VC_X
    CALL cw
    CALL cend
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 9
    JNZ r1, kt_3
    LI r1, 2
    ST r1, r0, VC_X            ; condiciones de módulo  (cA mod K) < K2,  A = c2 (reloj) o c6 (memoria)
km_a:
    LI r1, 2
    ST r1, r0, VC_Y
km_k:
    LI r1, 1
    ST r1, r0, VC_T2
km_2:
    LI r1, 3
    CALL cent
    LD r5, r0, VC_X
    LD r4, r5, CSRC
    CALL ctl_ld
    LI r1, OP_MODI
    LI r2, 1
    LI r3, 0
    LD r4, r0, VC_Y
    CALL cw
    LI r1, OP_SLTI
    LI r2, 1
    LI r3, 0
    LD r4, r0, VC_T2
    CALL cw
    CALL cend
    LD r1, r0, VC_T2
    ADDI r1, 1
    ST r1, r0, VC_T2
    LD r2, r0, VC_Y
    SLT r1, r2
    JNZ r1, km_2
    LD r1, r0, VC_Y
    ADDI r1, 1
    ST r1, r0, VC_Y
    SLTI r1, 9
    JNZ r1, km_k
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 4
    JNZ r1, km_a
    LI r5, VT_B                 ; valores
    ST r5, r0, VC_E
    LI r1, 0
    ST r1, r0, VC_X
kt_4:                           ; c0 c1 c2 c6
    LI r1, 1
    CALL cent
    LD r5, r0, VC_X
    LD r4, r5, CSRC
    CALL ctl_ld
    CALL cend
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 4
    JNZ r1, kt_4
    LI r1, 0
    ST r1, r0, VC_X
kt_5:                           ; constantes 0 1 2
    LI r1, 1
    CALL cent
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    LD r4, r0, VC_X
    CALL cw
    CALL cend
    LD r1, r0, VC_X
    ADDI r1, 1
    ST r1, r0, VC_X
    SLTI r1, 3
    JNZ r1, kt_5
    LI r1, 2                    ; !c1
    CALL cent
    LI r4, 1
    CALL ctl_ld
    LI r1, OP_SEQI
    LI r2, 1
    LI r3, 0
    LI r4, 0
    CALL cw
    CALL cend
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, VC_WST
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, VC_WRET
    LI r1, OP_JZ
    LI r2, 1
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, VC_WJZ
    LI r1, OP_JMP
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, VC_WJM
    POP lr
    RET

cbfin:                          ; -> r1 = largo del módulo armado (0 si pasa de 16)
    LD r1, r0, VC_PT
    LI r2, CB_W
    SUB r1, r2
    MOV r2, r1
    SLTI r2, 17
    JNZ r2, cbf_ok
    LI r1, 0
cbf_ok:
    RET

cb1:                            ; módulo de 1 rama:  C1 ; JZ ; A ; JMP ; B ; ST ; RET
    PUSH lr
    LI r1, CB_W
    ST r1, r0, VC_PT
    LD r1, r0, VC_I1
    SHLI r1, 2
    ADDI r1, CT_B
    CALL cpe
    LD r1, r0, VC_VA
    SHLI r1, 2
    LD r2, r1, VT_B
    ADDI r2, 1
    LD r3, r0, VC_WJZ
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_VA
    SHLI r1, 2
    ADDI r1, VT_B
    CALL cpe
    LD r1, r0, VC_VB
    SHLI r1, 2
    LD r2, r1, VT_B
    LD r3, r0, VC_WJM
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_VB
    SHLI r1, 2
    ADDI r1, VT_B
    CALL cpe
    LD r3, r0, VC_WST
    CALL emitw
    LD r3, r0, VC_WRET
    CALL emitw
    CALL cbfin
    POP lr
    RET

cb2:                            ; módulo de 2 ramas:  C1 ; JZ ; A ; JMP ; C2 ; JZ ; B ; JMP ; C ; ST ; RET
    PUSH lr
    LI r1, CB_W
    ST r1, r0, VC_PT
    LD r1, r0, VC_I1
    SHLI r1, 2
    ADDI r1, CT_B
    CALL cpe
    LD r1, r0, VC_VA
    SHLI r1, 2
    LD r2, r1, VT_B
    ADDI r2, 1
    LD r3, r0, VC_WJZ
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_VA
    SHLI r1, 2
    ADDI r1, VT_B
    CALL cpe
    LD r1, r0, VC_I2            ; JMP al final: |C2| + 1 + |B| + 1 + |C|
    SHLI r1, 2
    LD r2, r1, CT_B
    ADDI r2, 2
    LD r1, r0, VC_VB
    SHLI r1, 2
    LD r4, r1, VT_B
    ADD r2, r4
    LD r1, r0, VC_VC
    SHLI r1, 2
    LD r4, r1, VT_B
    ADD r2, r4
    LD r3, r0, VC_WJM
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_I2
    SHLI r1, 2
    ADDI r1, CT_B
    CALL cpe
    LD r1, r0, VC_VB
    SHLI r1, 2
    LD r2, r1, VT_B
    ADDI r2, 1
    LD r3, r0, VC_WJZ
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_VB
    SHLI r1, 2
    ADDI r1, VT_B
    CALL cpe
    LD r1, r0, VC_VC
    SHLI r1, 2
    LD r2, r1, VT_B
    LD r3, r0, VC_WJM
    OR r3, r2
    CALL emitw
    LD r1, r0, VC_VC
    SHLI r1, 2
    ADDI r1, VT_B
    CALL cpe
    LD r3, r0, VC_WST
    CALL emitw
    LD r3, r0, VC_WRET
    CALL emitw
    CALL cbfin
    POP lr
    RET

kb_clr:                         ; cadena vacía
    LI r2, 0
    LI r3, NSLOT
kb_cl:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, kb_cl
    RET

kb_try:                         ; r1 = largo del módulo en CB_W -> lo verifica, lo instala en el slot 0 y prueba los actualizadores; r1 = 1 si resuelve
    PUSH lr
    ST r1, r0, VC_N
    LI r1, 1
    ST r1, r0, V_FAST           ; solo importa si el error es 0
    CALL kb_try2
    LI r2, 0
    ST r2, r0, V_FAST
    POP lr
    RET
kb_try2:
    PUSH lr
    LD r1, r0, VC_N
    MOV r2, r1
    LI r1, CB_W
    CALL verificar              ; la seguridad sigue siendo del verificador del sistema
    JNZ r1, kb_tn
    LI r1, CB_W
    LI r2, P_MODS
    LD r3, r0, VC_N
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST
    LD r1, r0, VC_N
    ST r1, r0, P_NC
    LI r1, 0
    ST r1, r0, VC_U
kb_u:
    LD r1, r0, VC_U
    JNZ r1, kb_uu
    LI r1, 0
    ST r1, r0, P_EST+1
    ST r1, r0, P_NC+1
    JMP kb_ue
kb_uu:
    ADDI r1, -1
    SHLI r1, 3
    ADDI r1, M2_T4
    LI r2, 1
    CALL inst_mod
    JZ r1, kb_un
kb_ue:
    LI r1, 0
    LI r2, 1
    CALL evaluar_int_rango
    JNZ r1, kb_un
    LI r1, 1
    LI r2, 2
    CALL evaluar_int_rango
    JNZ r1, kb_un
    CALL evaluar
    JNZ r1, kb_un
    CALL validar_prueba
    JNZ r1, kb_un
    LD r2, r0, P_PARES
    ADDI r2, 1
    ST r2, r0, P_PARES
    LI r1, 1
    POP lr
    RET
kb_un:
    LD r1, r0, VC_U
    ADDI r1, 1
    ST r1, r0, VC_U
    SLTI r1, 8
    JNZ r1, kb_u
    LI r1, 0
    ST r1, r0, P_EST+1
    ST r1, r0, P_NC+1
kb_tn:
    LI r1, 0
    POP lr
    RET

buscar_cond:                    ; -> r1 = 1 si una política condicional resuelve y generaliza (queda instalada); si no, r1 = 0 y la cadena queda vacía
    PUSH lr
    LD r1, r0, VC_C
    JNZ r1, kb_t
    CALL cond_tablas
    LI r1, 1
    ST r1, r0, VC_C
kb_t:
    LD r1, r0, VM_L
    JNZ r1, kb_m
    CALL mem_tablas2
    LI r1, 1
    ST r1, r0, VM_L
kb_m:
    LD r1, r0, P_PARTRY
    ADDI r1, 1
    ST r1, r0, P_PARTRY
    CALL kb_clr
    LI r1, 0
    ST r1, r0, VC_I1
kb_1i:                          ; ---- pasada 1: cond ? A : B
    LI r1, 0
    ST r1, r0, VC_VA
kb_1a:
    LI r1, 0
    ST r1, r0, VC_VB
kb_1b:
    LD r1, r0, VC_VA
    LD r2, r0, VC_VB
    SUB r1, r2
    JZ r1, kb_1n
    CALL cb1
    JZ r1, kb_1n
    CALL kb_try
    JNZ r1, kb_ok
kb_1n:
    LD r1, r0, VC_VB
    ADDI r1, 1
    ST r1, r0, VC_VB
    SLTI r1, 8
    JNZ r1, kb_1b
    LD r1, r0, VC_VA
    ADDI r1, 1
    ST r1, r0, VC_VA
    SLTI r1, 8
    JNZ r1, kb_1a
    LD r1, r0, VC_I1
    ADDI r1, 1
    ST r1, r0, VC_I1
    SLTI r1, NCOND1
    JNZ r1, kb_1i
    LI r1, 0
    ST r1, r0, VC_I1
kb_2i:                          ; ---- pasada 2: cond1 ? A : cond2 ? B : C   (cond2 solo simple: cX o c6<k)
    LI r1, 0
    ST r1, r0, VC_I2
kb_2j:
    LD r1, r0, VC_I2
    LD r2, r0, VC_I1
    SUB r2, r1
    JZ r2, kb_2jn
    MOV r2, r1
    SLTI r2, 16
    MOV r3, r1
    SLTI r3, 4
    SUB r2, r3
    JNZ r2, kb_2jn
    LI r1, 0
    ST r1, r0, VC_VA
kb_2a:
    LI r1, 0
    ST r1, r0, VC_VB
kb_2b:
    LD r1, r0, VC_VA
    LD r2, r0, VC_VB
    SUB r1, r2
    JZ r1, kb_2bn
    LI r1, 0
    ST r1, r0, VC_VC
kb_2c:
    LD r1, r0, VC_VB
    LD r2, r0, VC_VC
    SUB r1, r2
    JZ r1, kb_2cn
    CALL cb2
    JZ r1, kb_2cn
    CALL kb_try
    JNZ r1, kb_ok
kb_2cn:
    LD r1, r0, VC_VC
    ADDI r1, 1
    ST r1, r0, VC_VC
    SLTI r1, 8
    JNZ r1, kb_2c
kb_2bn:
    LD r1, r0, VC_VB
    ADDI r1, 1
    ST r1, r0, VC_VB
    SLTI r1, 8
    JNZ r1, kb_2b
    LD r1, r0, VC_VA
    ADDI r1, 1
    ST r1, r0, VC_VA
    SLTI r1, 8
    JNZ r1, kb_2a
kb_2jn:
    LD r1, r0, VC_I2
    ADDI r1, 1
    ST r1, r0, VC_I2
    SLTI r1, 24
    JNZ r1, kb_2j
    LD r1, r0, VC_I1
    ADDI r1, 1
    ST r1, r0, VC_I1
    SLTI r1, 24
    JNZ r1, kb_2i
    CALL kb_clr
    LI r1, 0
    POP lr
    RET
kb_ok:
    LI r1, 1
    POP lr
    RET

; =====================================================================
;  DIAGNÓSTICO: 12 celdas (tipo de entorno x pista/reloj/distancia; N y P se sortean por intento). El generador elige la celda según lo que ya domina.
; =====================================================================
CELLK:   .word 1, 1, 2, 2, 2, 2, 3, 3, 4, 4, 4, 4, 2, 3              ; tipo de entorno
CELLF:   .word 0, 1, 0, 33, 64, 192, 0, 16, 0, 16, 64, 80, 224, 32       ; 1 sin reloj, 16 sin pista, 32 solo distancia, 64 periódico, 128 (+64) con reloj
CELLPRE: .word 0, 0, 0, 0, 0, 0, 0, 0, 0x40, 0x80, 0x40, 0x80, 0x8, 0x8    ; celdas que deben tener un acierto antes de habilitar esta (la puerta, con o sin pista)
CELLNB:  .word 0x46, 0x1, 0x119, 0x3004, 0x424, 0x1010, 0x2581, 0xA40, 0x644, 0x980, 0x950, 0x680, 0x28, 0x48   ; vecinas: difieren en un solo factor

muestrear_param:                ; r3 = celda -> r1 = campo 1 de la misión: N (1..max) o R + 16*P; el máximo sube con la frontera ya resuelta
    PUSH lr
    LD r4, r3, CELLT
    SHRI r4, 12
    ANDI r4, 15
    ADDI r4, 2
    MOV r5, r4
    SLTI r5, 9
    JNZ r5, mp_c
    LI r4, 8                    ; cota de diseño: los contadores del buscador llegan a k <= 8 y los módulos a K <= 8
mp_c:
    LD r2, r3, CELLF
    ANDI r2, 64
    JNZ r2, mp_p
    MOV r3, r4
    CALL rand_n
    ADDI r1, 1
    POP lr
    RET
mp_p:
    MOV r3, r4
    ADDI r3, -1
    CALL rand_n
    ADDI r1, 2                  ; P en 2..max
    ST r1, r0, VC_X2
    MOV r3, r1
    ADDI r3, -1
    CALL rand_n
    ADDI r1, 1                  ; R en 1..P-1
    LD r2, r0, VC_X2
    SHLI r2, 4
    OR r1, r2
    POP lr
    RET

pick_bit:                       ; r1 = máscara (no cero) -> r1 = índice de un bit encendido elegido al azar
    PUSH lr
    ST r1, r0, VC_X2
    LI r2, 0
    LI r3, 0
pb_c:
    LD r4, r0, VC_X2
    SHR r4, r3
    ANDI r4, 1
    ADD r2, r4
    ADDI r3, 1
    MOV r4, r3
    SLTI r4, NCELL
    JNZ r4, pb_c
    MOV r3, r2
    CALL rand_n
    ST r1, r0, VC_K2
    LI r3, 0
pb_s:
    LD r4, r0, VC_X2
    SHR r4, r3
    ANDI r4, 1
    JZ r4, pb_n
    LD r2, r0, VC_K2
    JZ r2, pb_f
    ADDI r2, -1
    ST r2, r0, VC_K2
pb_n:
    ADDI r3, 1
    JMP pb_s
pb_f:
    MOV r1, r3
    POP lr
    RET

elegir_celda:                   ; -> r1 = tipo de entorno (1..4); P_CELL = la celda elegida
    PUSH lr
    LI r2, FORZAR_CELDA         ; (pruebas) 0..NCELL-1 fuerza siempre esa celda
    MOV r3, r2
    SLTI r3, NCELL
    JZ r3, ec_nf
    ST r2, r0, P_CELL
    LD r1, r2, CELLK
    POP lr
    RET
ec_nf:
    LI r1, 0
    ST r1, r0, VC_MS
    ST r1, r0, VC_MF
    ST r1, r0, VC_MN
    ST r1, r0, VC_K
ec_l:
    LD r2, r0, VC_K
    LD r3, r2, CELLT
    LI r4, 1
    SHL r4, r2
    MOV r5, r3
    SHRI r5, 8
    ANDI r5, 15
    JNZ r5, ec_t
    LD r6, r0, VC_MN
    OR r6, r4
    ST r6, r0, VC_MN
    JMP ec_n
ec_t:
    MOV r7, r3
    ANDI r3, 1
    JZ r3, ec_f
    LD r6, r0, VC_MS
    OR r6, r4
    ST r6, r0, VC_MS
    JMP ec_n
ec_f:
    MOV r3, r5
    SLTI r3, 4
    JNZ r3, ec_fa
    ANDI r7, 15
    JZ r7, ec_n                 ; fallo confirmado (4 o más intentos y ninguno de los últimos 4 acertó): ya no se reintenta
ec_fa:
    LD r6, r0, VC_MF
    OR r6, r4
    ST r6, r0, VC_MF
ec_n:
    LD r2, r0, VC_K
    ADDI r2, 1
    ST r2, r0, VC_K
    SLTI r2, NCELL
    JNZ r2, ec_l
    LI r1, 0                    ; habilitadas: las celdas cuyos prerrequisitos ya tienen un acierto
    ST r1, r0, VC_X2
    ST r1, r0, VC_K
ee_l:
    LD r2, r0, VC_K
    LD r3, r2, CELLPRE
    LD r4, r0, VC_MS
    AND r4, r3
    SUB r4, r3
    JNZ r4, ee_n
    LI r4, 1
    SHL r4, r2
    LD r5, r0, VC_X2
    OR r5, r4
    ST r5, r0, VC_X2
ee_n:
    LD r2, r0, VC_K
    ADDI r2, 1
    ST r2, r0, VC_K
    SLTI r2, NCELL
    JNZ r2, ee_l
    LD r1, r0, VC_MN
    LD r2, r0, VC_X2
    AND r1, r2
    ST r1, r0, VC_MN
    LD r1, r0, VC_MF
    AND r1, r2
    ST r1, r0, VC_MF
    LI r1, 0                    ; frontera = celdas nuevas vecinas de alguna ya resuelta
    ST r1, r0, VC_SET
    ST r1, r0, VC_K
ec_b:
    LD r2, r0, VC_K
    LD r3, r0, VC_MS
    SHR r3, r2
    ANDI r3, 1
    JZ r3, ec_bn
    LD r3, r2, CELLNB
    LD r4, r0, VC_SET
    OR r4, r3
    ST r4, r0, VC_SET
ec_bn:
    LD r2, r0, VC_K
    ADDI r2, 1
    ST r2, r0, VC_K
    SLTI r2, NCELL
    JNZ r2, ec_b
    LD r1, r0, VC_SET
    LD r2, r0, VC_MN
    AND r1, r2
    ST r1, r0, VC_SET
    LD r1, r0, VC_MS
    JNZ r1, ec_w
    LD r1, r0, VC_MN            ; arranque en frío: la celda más simple que no se probó
    JNZ r1, ec_c
    LD r1, r0, VC_MF
ec_c:
    JNZ r1, ec_c0
    LI r2, 0                    ; (todo confirmado como fallo: se repite la celda más simple)
    JMP ec_done
ec_c0:
    LI r2, 0
ec_lb:
    MOV r3, r1
    SHR r3, r2
    ANDI r3, 1
    JNZ r3, ec_done
    ADDI r2, 1
    JMP ec_lb
ec_done:
    ST r2, r0, P_CELL
    JMP ec_ret
ec_w:
    LI r3, 8                    ; 50% frontera, 25% repasar una resuelta, 12,5% reintentar una fallida, 12,5% una nueva cualquiera
    CALL rand_n
    MOV r2, r1
    SLTI r2, 4
    JNZ r2, ec_s1
    MOV r2, r1
    SLTI r2, 6
    JNZ r2, ec_s2
    MOV r2, r1
    SLTI r2, 7
    JNZ r2, ec_s3
    LD r1, r0, VC_MN
    JMP ec_p0
ec_s1:
    LD r1, r0, VC_SET
    JMP ec_p0
ec_s2:
    LD r1, r0, VC_MS
    JMP ec_p0
ec_s3:
    LD r1, r0, VC_MF
ec_p0:
    JNZ r1, ec_p                ; si ese conjunto está vacío, se cae al siguiente que tenga algo
    LD r1, r0, VC_SET
    JNZ r1, ec_p
    LD r1, r0, VC_MN
    JNZ r1, ec_p
    LD r1, r0, VC_MF
    JNZ r1, ec_p
    LD r1, r0, VC_MS
ec_p:
    JNZ r1, ec_pk
    LI r1, 0
    ST r1, r0, P_CELL
    JMP ec_ret
ec_pk:
    CALL pick_bit
    ST r1, r0, P_CELL
ec_ret:
    LD r2, r0, P_CELL
    LD r1, r2, CELLK
    POP lr
    RET

imprimir_celdas:                ; informe diagnóstico: tasa de acierto reciente por celda
    PUSH lr
    LI r1, str_cel
    CALL puts
    CALL putnl
    LI r1, 0
    ST r1, r0, VC_K
pc_l:
    LI r1, str_sp3
    CALL puts
    LD r2, r0, VC_K
    LD r1, r2, CELLK
    ADDI r1, -1
    LD r1, r1, CNOMBRES
    CALL puts
    LD r2, r0, VC_K
    LD r1, r2, CELLK
    SEQI r1, 1
    JNZ r1, pc_ln
    LD r1, r2, CELLK
    SEQI r1, 3
    JNZ r1, pc_pn
    LD r1, r2, CELLF
    ANDI r1, 64
    JZ r1, pc_nn
    LI r1, str_per
    CALL puts
    LD r2, r0, VC_K
    LD r1, r2, CELLK
    SEQI r1, 4
    JNZ r1, pc_pk
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    ANDI r1, 128
    JZ r1, pc_psr
    LI r1, str_ccr
    CALL puts
    JMP pc_pd
pc_psr:
    LI r1, str_sinr
    CALL puts
pc_pd:
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    ANDI r1, 32
    JZ r1, pc_x
    LI r1, str_dist
    CALL puts
    JMP pc_x
pc_pk:                          ; periódico + puerta: solo falta indicar si es sin pista
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    ANDI r1, 16
    JZ r1, pc_x
    LI r1, str_sinp
    CALL puts
    JMP pc_x
pc_nn:
pc_pn:
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    ANDI r1, 32
    JZ r1, pc_pp
    LI r1, str_dist
    CALL puts
    JMP pc_x
pc_pp:
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    JZ r1, pc_x
    LI r1, str_sinp
    CALL puts
    JMP pc_x
pc_ln:
    LD r2, r0, VC_K
    LD r1, r2, CELLF
    JZ r1, pc_x
    LI r1, str_sinr
    CALL puts
pc_x:
    LD r2, r0, VC_K
    LD r1, r2, CELLK
    ANDI r1, 1
    JNZ r1, pc_xf
    LI r1, str_fr               ; celdas con parámetro: hasta dónde llegó (N o P resuelto más alto)
    CALL puts
    LD r2, r0, VC_K
    LD r1, r2, CELLT
    SHRI r1, 12
    ANDI r1, 15
    CALL putn
pc_xf:
    LI r1, str_dp
    CALL puts
    LD r2, r0, VC_K
    LD r3, r2, CELLT
    MOV r4, r3
    SHRI r4, 8
    ANDI r4, 15
    JNZ r4, pc_t
    LI r1, str_np
    CALL puts
    JMP pc_nx
pc_t:
    ST r4, r0, VC_CNT
    ANDI r3, 255
    LI r5, 1
    SHL r5, r4
    ADDI r5, -1
    AND r3, r5                  ; solo los últimos n intentos
    LI r6, 0
pc_p:
    JZ r3, pc_pf
    MOV r5, r3
    ANDI r5, 1
    ADD r6, r5
    SHRI r3, 1
    JMP pc_p
pc_pf:
    ST r6, r0, VC_K2
    MOV r1, r6
    CALL putn
    LI r1, 47
    CALL putc
    LD r1, r0, VC_CNT
    CALL putn
    LD r1, r0, VC_K2
    JNZ r1, pc_nx
    LI r1, str_fuera
    CALL puts
pc_nx:
    CALL putnl
    LD r2, r0, VC_K
    ADDI r2, 1
    ST r2, r0, VC_K
    SLTI r2, NCELL
    JNZ r2, pc_l
    POP lr
    RET
CNOMBRES: .word str_ck1, str_ck2, str_ck3, str_ck4

.endif
construir_voraz:                ; mientras haya lugar y mejore, agrega a la cadena la mejor extensión de un módulo
    PUSH lr
    LI r1, 15
    ST r1, r0, V_KIND
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    ST r1, r0, V_ECUR
cv_paso:
    CALL slot_libre
    ST r1, r0, V_SLOT
    LD r2, r1, P_EST
    JNZ r2, cv_fin              ; no queda lugar
    LD r2, r0, V_ECUR
    JZ r2, cv_fin               ; ya resuelve el entrenamiento
    LD r2, r0, P_INT+15
    ADDI r2, 1
    ST r2, r0, P_INT+15
    CALL mejor_extension
    LD r1, r0, V_EBEST
    LD r2, r0, V_ECUR
    SLT r1, r2
    JZ r1, cv_fin               ; ninguna extensión mejora
    LD r3, r0, V_EBN
    ST r3, r0, PRO_N
    LI r1, V_EBW
    LI r2, PRO_W
    CALL copiar
    CALL aplicar
    JNZ r1, cv_fin
    LD r1, r0, V_EBEST
    ST r1, r0, V_ECUR
    LD r2, r0, P_REC+15
    ADDI r2, 1
    ST r2, r0, P_REC+15
    JMP cv_paso
cv_fin:
    POP lr
    RET

.if MODO
probar_candidato:               ; instala la propuesta PRO (con verificación), la evalúa y la deshace;
    PUSH lr                     ; si está entre las TOPK mejores, la recuerda
    CALL aplicar
    JNZ r1, pcd_f
    CALL evaluar
    ST r1, r0, V_ETMP
    CALL revertir
    LI r1, 0
    ST r1, r0, V_EWE            ; error de la peor entrada del top
    ST r1, r0, V_EW             ; y su índice
    ST r1, r0, V_EJ
pcd_l:
    LD r3, r0, V_EJ
    LD r1, r3, TOPE
    LD r2, r0, V_EWE
    SLT r2, r1
    JZ r2, pcd_n
    ST r1, r0, V_EWE
    ST r3, r0, V_EW
pcd_n:
    LD r3, r0, V_EJ
    ADDI r3, 1
    ST r3, r0, V_EJ
    SLTI r3, TOPK
    JNZ r3, pcd_l
    LD r1, r0, V_ETMP
    LD r2, r0, V_EWE
    SLT r1, r2
    JZ r1, pcd_f                ; no entra en el top
    LD r3, r0, V_EW
    LD r1, r0, V_ETMP
    ST r1, r3, TOPE
    LD r1, r0, PRO_N
    ST r1, r3, TOPN
    MOV r2, r3
    SHLI r2, 4
    ADDI r2, TOPW
    LI r1, PRO_W
    LI r3, 16
    CALL copiar
pcd_f:
    POP lr
    RET

.else
probar_candidato:               ; instala la propuesta PRO (con verificación), la evalúa y la deshace;
    PUSH lr                     ; si está entre las TOPK mejores, la recuerda
    CALL aplicar
    JNZ r1, pcd_f
    LI r1, 0
    ST r1, r0, V_EWE            ; error de la peor entrada del top
    ST r1, r0, V_EW             ; y su índice
    ST r1, r0, V_EJ
pcd_l:
    LD r3, r0, V_EJ
    LD r1, r3, TOPE
    LD r2, r0, V_EWE
    SLT r2, r1
    JZ r2, pcd_n
    ST r1, r0, V_EWE
    ST r3, r0, V_EW
pcd_n:
    LD r3, r0, V_EJ
    ADDI r3, 1
    ST r3, r0, V_EJ
    SLTI r3, TOPK
    JNZ r3, pcd_l
    LD r1, r0, V_EWE
    ST r1, r0, V_ELIM           ; descarte rápido: si el error parcial ya iguala al peor del top, no entra
    CALL evaluar
    ST r1, r0, V_ETMP
    LI r1, 0
    ST r1, r0, V_ELIM
    CALL revertir
    LD r1, r0, V_ETMP
    LD r2, r0, V_EWE
    SLT r1, r2
    JZ r1, pcd_f                ; no entra en el top
    LD r3, r0, V_EW
    LD r1, r0, V_ETMP
    ST r1, r3, TOPE
    LD r1, r0, PRO_N
    ST r1, r3, TOPN
    MOV r2, r3
    SHLI r2, 4
    ADDI r2, TOPW
    LI r1, PRO_W
    LI r3, 16
    CALL copiar
pcd_f:
    POP lr
    RET

.endif

elegir_top:                     ; entre los mejores candidatos: 60% el mejor, 40% otro al azar (si también mejora)
    PUSH lr
    LIW r1, 0x7FFFFFFF
    ST r1, r0, V_EWE
    LI r1, 0
    ST r1, r0, V_EW
    ST r1, r0, V_EJ
et2_l:
    LD r3, r0, V_EJ
    LD r1, r3, TOPE
    LD r2, r0, V_EWE
    SLT r1, r2
    JZ r1, et2_n
    LD r1, r3, TOPE
    ST r1, r0, V_EWE
    ST r3, r0, V_EW
et2_n:
    LD r3, r0, V_EJ
    ADDI r3, 1
    ST r3, r0, V_EJ
    SLTI r3, TOPK
    JNZ r3, et2_l
    LI r3, 10
    CALL rand_n
    SLTI r1, 6
    JNZ r1, et2_ok              ; 60%: el mejor
    LI r3, TOPK
    CALL rand_n
    MOV r3, r1
    LD r1, r3, TOPE
    LD r2, r0, V_ECUR
    SLT r1, r2
    JZ r1, et2_ok               ; ese no mejora: se queda el mejor
    ST r3, r0, V_EW
et2_ok:
    LD r3, r0, V_EW
    LD r1, r3, TOPE
    ST r1, r0, V_EBEST
    LD r1, r3, TOPN
    ST r1, r0, V_EBN
    MOV r1, r3
    SHLI r1, 4
    ADDI r1, TOPW
    LI r2, V_EBW
    LI r3, 16
    CALL copiar
    POP lr
    RET

cand_cadena:                    ; arma en PRO el módulo de cadena  LD fuente ; operando ; OP ; ST c7  (fuente V_ES, operando V_EO, operación V_EP2)
    PUSH lr
    LD r1, r0, V_ES
    CALL src_canal
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W
.if TECLADO
    LD r1, r0, V_EO             ; operando 23 = el resultado parcial c7 (permite c7 OP c7: cuadrados, potencias); 7..22 = constantes 0..15
    SEQI r1, 23
    JZ r1, cdn_k
    LI r4, CH+7
    LI r1, OP_LD
    JMP me_w
cdn_k:
.endif
    LD r1, r0, V_EO
    MOV r2, r1
    SLTI r2, 7
    JZ r2, me_k
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    JMP me_w
me_k:
    ADDI r1, -7                 ; operandos 7..10 = constantes 0..3
    MOV r4, r1
    LI r1, OP_LI
me_w:
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LD r1, r0, V_EP2
    LD r1, r1, ALUOPS
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, 5
    ST r1, r0, PRO_N
    POP lr
    RET

cand_selector:                  ; arma en PRO un selector máx/mín  (A = V_ES, B = V_EO, orientación V_EP2)
    PUSH lr
    LD r1, r0, V_ES
    CALL src_canal
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W
    LD r1, r0, V_EO
    CALL src_canal
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, OP_MOV
    LI r2, 3
    LD r3, r0, V_EP2
    ADDI r3, 1
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LD r5, r0, V_EP2
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    SUB r3, r5
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+5
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W+6
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+7
    LI r1, 8
    ST r1, r0, PRO_N
    POP lr
    RET

; ---- ACUMULADOR (9 palabras):  c7 = c7 <acc> [NO] (cA <op> B)
;      0 LD r1,c7  1 LD r2,cA  2 LD r3,cB | LI r3,k  3 <op> r2,r3  4 XORI r2,1 | ADDI r2,0  5 <acc> r1,r2  6 ST r1,c7  7 (relleno)  8 RET
;      con acc = MOV el acumulador se FIJA (c7 = ...) en lugar de acumular
.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
cand_fold:
    PUSH lr
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W
    LD r4, r0, V_FA
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LD r1, r0, V_FB
    MOV r2, r1
    SLTI r2, 7
    JZ r2, cf_k
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    JMP cf_w
cf_k:
    ADDI r1, -7
    MOV r4, r1
    LI r1, OP_LI
cf_w:
    LI r2, 3
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LD r1, r0, V_FO
    LD r1, r1, FOPS
    LI r2, 2
    LI r3, 3
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+3
    LD r1, r0, V_FN
    JZ r1, cf_nn
    LI r1, OP_XORI
    LI r4, 1
    JMP cf_n
cf_nn:
    LI r1, OP_ADDI
    LI r4, 0
cf_n:
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+4
    LD r1, r0, V_FC
    LD r1, r1, ACCOPS
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+5
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W+6
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 4
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+7
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+8
    LI r1, 9
    ST r1, r0, PRO_N
    POP lr
    RET
.endif

; ---- BUCLE FILTRADO (12 palabras): suma el contador solo si (contador & máscara) cumple una condición
;      0 LI r1,init  1 LD r3,c<cuenta>  2 ANDI r3,7  3 JZ r3,+6  4 MOV r4,r3  5 ANDI r4,máscara  6 JNZ|JZ r4,+1
;      7 <op> r1,r3  8 ADDI r3,-1  9 JNZ r3,-6  10 ST r1,c7  11 RET
.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
cand_bf:
    PUSH lr
    LD r4, r0, V_FA
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W
    LD r4, r0, V_FB
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 3
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, OP_ANDI
    LI r2, 3
    LI r3, 0
    LI r4, 7
    CALL armar
    ST r1, r0, PRO_W+2
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 6
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 3
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+4
    LD r4, r0, V_FO
    SHLI r4, 1
    ADDI r4, 1
    LI r1, OP_ANDI
    LI r2, 4
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+5
    LD r1, r0, V_FN
    JZ r1, bfc_p0
    LI r1, OP_JZ
    JMP bfc_p1
bfc_p0:
    LI r1, OP_JNZ
bfc_p1:
    LI r2, 4
    LI r3, 0
    LI r4, 1
    CALL armar
    ST r1, r0, PRO_W+6
    LD r1, r0, V_FC
    LD r1, r1, BFOPS
    LI r2, 1
    LI r3, 3
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+7
    LI r1, OP_ADDI
    LI r2, 3
    LI r3, 0
    LI r4, 65535
    CALL armar
    ST r1, r0, PRO_W+8
    LI r1, OP_JNZ
    LI r2, 3
    LI r3, 0
    LI r4, 65530
    CALL armar
    ST r1, r0, PRO_W+9
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W+10
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+11
    LI r1, 12
    ST r1, r0, PRO_N
    POP lr
    RET
.endif

; =====================================================================
;  LEVANTAMIENTO (solo MODO=0): los acertijos de 1-2 entradas ya resueltos quedan en P_RLIB (tabla propia, sin
;  evicción) y tres operadores generales los componen en UN módulo: MAPRED, PARES y BUCLE con filtro.
;  Cada módulo armado pasa por el mismo verificar que cualquier otro candidato.
; =====================================================================
.ifnot MODO
.equ RL_N,      18               ; piezas en la tabla
.equ RL_ENT,    12               ; [nº de slots, nº de entradas, 5 palabras slot A, 5 palabras slot B]
.equ RL_DESDE,  8                ; solo se guardan piezas de los acertijos (misión >= 8) y de las inventadas
.equ P_RLIB,    PERS+800
.equ RV_K,      VARS+170
.equ RV_P,      VARS+171
.equ RV_S,      VARS+172
.equ RV_OR,     VARS+173
.equ V_LPC,     VARS+174
.equ V_LA,      VARS+175
.equ V_LB,      VARS+176
.equ V_LR,      VARS+177
.equ V_LT,      VARS+178
.equ RV_I,      VARS+179
.equ RV_F,      VARS+180
.equ RV_O,      VARS+181
.equ RV_M,      VARS+182
.equ RV_M2,     VARS+183
.equ RV_N,      VARS+184
.equ RV_ACC,    VARS+185
.equ RV_NEW,    VARS+186
.equ RV_TMP,    VARS+187
.equ RV_J2,     VARS+188
.equ RV_PP,     VARS+189
.equ RV_Y,      VARS+190
.equ RV_NS,     VARS+191
.equ RV_T1,     VARS+192
.equ RV_E,      VARS+200         ; 12 palabras: la entrada candidata a guardarse

emit_w:                         ; r1 = palabra -> se agrega a PRO (si se llena, el tamaño queda en 31 y verificar la rechaza)
    LD r2, r0, PRO_N
    MOV r3, r2
    SLTI r3, 28
    JNZ r3, ew_ok
    LI r2, 31
    ST r2, r0, PRO_N
    RET
ew_ok:
    ST r1, r2, PRO_W
    ADDI r2, 1
    ST r2, r0, PRO_N
    RET

emit_i:                         ; r1=op r2=rd r3=rs r4=imm
    PUSH lr
    CALL armar
    CALL emit_w
    POP lr
    RET

.if TECLADO                     ; tk61: desde aca (lo de antes es lo que mas se ejecuta), las salidas de las rutinas son un salto a estas
sal_0:
    LI r1, 0
sal_x:
    POP lr
    RET
sal_1:
    LI r1, 1
    POP lr
    RET
.salidas_cortas
.endif

emit_fin:                       ; ST r1 -> c7 ; RET
    PUSH lr
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    POP lr
    RET

patch_imm:                      ; r1 = índice en PRO_W, r2 = nuevo imm
    PUSH lr
    ST r1, r0, RV_T1
    LD r1, r1, PRO_W
    CALL w_setimm
    LD r2, r0, RV_T1
    ST r1, r2, PRO_W
    POP lr
    RET

; emite el código de la pieza V_LPC con A = V_LA y B = V_LB (descriptor: 0..7 canal, 16+r registro).
; El valor queda en el registro V_LR; V_LT es el temporal del operando. Una pieza = hasta 2 slots de 5 palabras:
;   LD r1,c(s) ; LD r2,c(t) | LI r2,k ; OP r1,r2 ; ST r1,c7 ; RET      (s = 7 en el 2º slot: el valor ya está en el registro)
emit_piece:
    PUSH lr
    LI r1, 0
    ST r1, r0, RV_K
ep_l:
    LD r1, r0, RV_K
    LD r2, r0, V_LPC
    LD r2, r2, 0
    SLT r1, r2
    JZ r1, ep_fin
    LD r1, r0, RV_K
    MULI r1, 5
    LD r2, r0, V_LPC
    ADD r1, r2
    ADDI r1, 2
    ST r1, r0, RV_P
    LD r2, r1, 0
    ANDI r2, 65535
    ADDI r2, 0-CH
    ST r2, r0, RV_S
    LD r3, r0, RV_K
    JZ r3, ep_carga
    SEQI r2, 7
    JNZ r2, ep_op
ep_carga:
    LD r2, r0, RV_S
    SEQI r2, 0
    JNZ r2, ep_ca
    LD r4, r0, V_LB
    JMP ep_cb
ep_ca:
    LD r4, r0, V_LA
ep_cb:
    MOV r2, r4
    SLTI r2, 16
    JZ r2, ep_reg
    ADDI r4, CH
    LI r1, OP_LD
    LD r2, r0, V_LR
    LI r3, 0
    CALL emit_i
    JMP ep_op
ep_reg:
    ADDI r4, -16
    LD r2, r0, V_LR
    MOV r3, r4
    SUB r3, r2
    JZ r3, ep_op
    LI r1, OP_MOV
    MOV r3, r4
    LI r4, 0
    CALL emit_i
ep_op:
    LD r1, r0, RV_P
    LD r2, r1, 1
    MOV r3, r2
    SHRI r3, 24
    SEQI r3, OP_LI
    JNZ r3, ep_const
    ANDI r2, 65535
    ADDI r2, 0-CH
    MOV r3, r2
    SEQI r3, 7
    JZ r3, ep_o1
    LD r4, r0, V_LR
    ADDI r4, 16
    JMP ep_o3
ep_o1:
    SEQI r2, 0
    JNZ r2, ep_o2
    LD r4, r0, V_LB
    JMP ep_o3
ep_o2:
    LD r4, r0, V_LA
ep_o3:
    MOV r2, r4
    SLTI r2, 16
    JZ r2, ep_o4
    ADDI r4, CH
    LI r1, OP_LD
    LD r2, r0, V_LT
    LI r3, 0
    CALL emit_i
    LD r4, r0, V_LT
    JMP ep_o5
ep_o4:
    ADDI r4, -16
ep_o5:
    ST r4, r0, RV_OR
    LD r1, r0, RV_P
    LD r1, r1, 2
    SHRI r1, 24
    LD r2, r0, V_LR
    LD r3, r0, RV_OR
    LI r4, 0
    CALL emit_i
    JMP ep_sig
ep_const:
    LD r1, r0, RV_P
    LD r4, r1, 1
    ANDI r4, 65535
    LD r1, r1, 2
    SHRI r1, 24
    MOV r2, r1
    SEQI r2, OP_SUB
    JZ r2, ep_c1
    LI r1, OP_ADDI
    LI r2, 0
    SUB r2, r4
    MOV r4, r2
    JMP ep_c2
ep_c1:
    LD r1, r1, IMMOP-4
ep_c2:
    LD r2, r0, V_LR
    LI r3, 0
    CALL emit_i
ep_sig:
    LD r1, r0, RV_K
    ADDI r1, 1
    ST r1, r0, RV_K
    JMP ep_l
ep_fin:
    POP lr
    RET

comb_set:                       ; combina acumulador (RV_ACC) y valor nuevo (RV_NEW) con la pieza V_LPC (de 1 slot)
    LD r1, r0, RV_M
    JNZ r1, cs_m1
    LD r2, r0, RV_ACC
    ADDI r2, 16
    ST r2, r0, V_LA
    LD r2, r0, RV_NEW
    ADDI r2, 16
    ST r2, r0, V_LB
    JMP cs_g
cs_m1:
    LD r2, r0, RV_NEW
    ADDI r2, 16
    ST r2, r0, V_LA
    LD r2, r0, RV_ACC
    ADDI r2, 16
    ST r2, r0, V_LB
cs_g:
    LD r1, r0, V_LPC
    LD r1, r1, 2
    ANDI r1, 65535
    ADDI r1, 0-CH
    JNZ r1, cs_rb
    LD r2, r0, V_LA
    JMP cs_r
cs_rb:
    LD r2, r0, V_LB
cs_r:
    ADDI r2, -16
    ST r2, r0, V_LR             ; el resultado se calcula en el registro del primer valor
    LD r2, r0, RV_TMP
    ST r2, r0, V_LT
    RET

emit_comb:
    PUSH lr
    CALL comb_set
    CALL emit_piece
    LD r1, r0, V_LR
    LD r2, r0, RV_ACC
    SUB r1, r2
    JZ r1, ec_x
    LI r1, OP_MOV
    LD r2, r0, RV_ACC
    LD r3, r0, V_LR
    LI r4, 0
    CALL emit_i
ec_x:
    POP lr
    RET

rl_cls:                         ; r1 = índice -> r1 = máscara: 1 unaria, 2 binaria de 1 slot, 4 binaria
    MULI r1, RL_ENT
    ADDI r1, P_RLIB
    LD r2, r1, 0
    JZ r2, rc_0
    LD r3, r1, 1
    MOV r4, r3
    SEQI r4, 1
    JZ r4, rc_b
    LI r1, 1
    RET
rc_b:
    SEQI r3, 2
    JZ r3, rc_0
    SEQI r2, 1
    JZ r2, rc_b2
    LI r1, 6
    RET
rc_b2:
    LI r1, 4
    RET
rc_0:
    LI r1, 0
    RET

set_lpc:                        ; r1 = índice -> V_LPC
    MULI r1, RL_ENT
    ADDI r1, P_RLIB
    ST r1, r0, V_LPC
    RET

.if TECLADO
emit_mm:                        ; tk39: emite  r1 = max(r1, r2)  (RV_O = RL_N)  o  min  (RV_O = RL_N+1), 4 palabras
    PUSH lr
    LD r5, r0, RV_O
    SEQI r5, RL_N               ; r5 = 1 si es max
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    JNZ r5, emm_a
    LI r3, 2
emm_a:
    LI r4, 0
    CALL emit_i
    LD r5, r0, RV_O
    SEQI r5, RL_N
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    JNZ r5, emm_b
    LI r3, 1
emm_b:
    LI r4, 0
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    POP lr
    RET
.endif

cand_mapred:                    ; c7 = op2( f(c0), f(c1), ... )  con f = identidad (RV_F = RL_N) o una pieza unaria
    PUSH lr
    LI r1, 0
    ST r1, r0, PRO_N
    ST r1, r0, RV_I
cmr_l:
    LD r1, r0, RV_I
    LI r2, 2
    JNZ r1, cmr_r
    LI r2, 1
cmr_r:
    ST r2, r0, V_LR
    LD r1, r0, RV_F
    SEQI r1, RL_N
    JZ r1, cmr_p
    LI r1, OP_LD
    LD r2, r0, V_LR
    LI r3, 0
    LD r4, r0, RV_I
    ADDI r4, CH
    CALL emit_i
    JMP cmr_c
cmr_p:
    LD r1, r0, RV_I
    ST r1, r0, V_LA
    ST r1, r0, V_LB
    LI r1, 3
    ST r1, r0, V_LT
    LD r1, r0, RV_F
    CALL set_lpc
    CALL emit_piece
cmr_c:
    LD r1, r0, RV_I
    JZ r1, cmr_n
.if TECLADO
    LD r1, r0, RV_O
    SLTI r1, RL_N
    JNZ r1, cmr_cl
    CALL emit_mm                ; tk39: r1 = max/min(r1, r2)
    JMP cmr_n
cmr_cl:
.endif
    LI r1, 1
    ST r1, r0, RV_ACC
    LI r1, 2
    ST r1, r0, RV_NEW
    LI r1, 3
    ST r1, r0, RV_TMP
    LD r1, r0, RV_O
    CALL set_lpc
    CALL emit_comb
cmr_n:
    LD r1, r0, RV_I
    ADDI r1, 1
    ST r1, r0, RV_I
    LD r2, r0, RV_N
    SLT r1, r2
    JNZ r1, cmr_l
    CALL emit_fin
    POP lr
    RET

st_put:                         ; r1 = a, r2 = b -> agrega el par a la tabla
    LD r3, r0, RV_NT
    SHLI r3, 1
    ST r1, r3, RV_TT
    ST r2, r3, RV_TT+1
    LD r3, r0, RV_NT
    ADDI r3, 1
    ST r3, r0, RV_NT
    RET

st_terms:                       ; llena RV_TT / RV_NT para la estencila RV_ST y nin = RV_N
    PUSH lr
    LI r1, 0
    ST r1, r0, RV_NT
    ST r1, r0, RV_K
    LD r1, r0, RV_ST
    SEQI r1, 4
    JZ r1, stt_n
    LD r1, r0, RV_N
    ADDI r1, -3
    JNZ r1, stt_x               ; todos los pares: solo con 3 entradas (con 4 no cabe en 16 palabras)
    LI r1, 0
    LI r2, 1
    CALL st_put
    LI r1, 0
    LI r2, 2
    CALL st_put
    LI r1, 1
    LI r2, 2
    CALL st_put
    JMP stt_x
stt_n:
    LD r1, r0, RV_N
    ADDI r1, -1                 ; cantidad de términos: n-1 (n-2 con salto de 2)
    LD r2, r0, RV_ST
    SEQI r2, 1
    JZ r2, stt_c
    ADDI r1, -1
stt_c:
    ST r1, r0, RV_S
stt_l:
    LD r1, r0, RV_K
    LD r2, r0, RV_S
    SLT r1, r2
    JZ r1, stt_x
    LD r1, r0, RV_K             ; i
    LD r4, r0, RV_ST
    JNZ r4, stt_a1
    MOV r2, r1                  ; vecinos: (i, i+1)
    ADDI r2, 1
    JMP stt_p
stt_a1:
    MOV r3, r4
    SEQI r3, 1
    JZ r3, stt_a2
    MOV r2, r1                  ; salto de 2: (i, i+2)
    ADDI r2, 2
    JMP stt_p
stt_a2:
    SEQI r4, 2
    JZ r4, stt_a3
    MOV r2, r1                  ; contra la primera: (0, i+1)
    ADDI r2, 1
    LI r1, 0
    JMP stt_p
stt_a3:
    LD r2, r0, RV_N             ; contra la última: (i, n-1)
    ADDI r2, -1
stt_p:
    CALL st_put
    LD r1, r0, RV_K
    ADDI r1, 1
    ST r1, r0, RV_K
    JMP stt_l
stt_x:
    POP lr
    RET

cand_pares:                     ; c7 = op2 sobre f2(a, b) para cada par (a, b) de la estencila RV_ST
    PUSH lr
    CALL st_terms
    LI r1, 0
    ST r1, r0, PRO_N
    ST r1, r0, RV_I
    LD r1, r0, RV_NT
    JNZ r1, cpr_l
    LI r1, 31                   ; la estencila no existe para esta aridad
    ST r1, r0, PRO_N
    POP lr
    RET
cpr_l:
    LD r1, r0, RV_I
    LI r2, 2
    JNZ r1, cpr_r
    LI r2, 1
cpr_r:
    ST r2, r0, V_LR
    LD r3, r0, RV_I
    SHLI r3, 1
    LD r1, r3, RV_TT
    LD r2, r3, RV_TT+1
    LD r3, r0, RV_M2
    JZ r3, cpr_a
    ST r2, r0, V_LA
    ST r1, r0, V_LB
    JMP cpr_b
cpr_a:
    ST r1, r0, V_LA
    ST r2, r0, V_LB
cpr_b:
    LI r1, 3
    ST r1, r0, V_LT
    LD r1, r0, RV_F
    CALL set_lpc
    CALL emit_piece
    LD r1, r0, RV_I
    JZ r1, cpr_n
    LI r1, 1
    ST r1, r0, RV_ACC
    LI r1, 2
    ST r1, r0, RV_NEW
    LI r1, 3
    ST r1, r0, RV_TMP
    LD r1, r0, RV_O
    CALL set_lpc
    CALL emit_comb
cpr_n:
    LD r1, r0, RV_I
    ADDI r1, 1
    ST r1, r0, RV_I
    LD r2, r0, RV_NT
    SLT r1, r2
    JNZ r1, cpr_l
    CALL emit_fin
    POP lr
    RET

cand_bucle:                     ; acc = init ; repetir x veces (contador i): si filtro(i) [no] salta ; acc = op2(acc, i)
    PUSH lr
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    LD r4, r0, RV_Y
    CALL emit_i
    LI r1, OP_LD
    LI r2, 3
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_ANDI
    LI r2, 3
    LI r3, 0
    LI r4, BUCLE_M
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, 19
    ST r1, r0, V_LA
    ST r1, r0, V_LB
    LI r1, 4
    ST r1, r0, V_LR
    LI r1, 5
    ST r1, r0, V_LT
    LD r1, r0, RV_F
    CALL set_lpc
    CALL emit_piece
    LD r1, r0, PRO_N
    ST r1, r0, RV_J2
.if TECLADO
    LD r1, r0, RV_PP
    SEQI r1, 1                  ; tk37: PP = 0 filtra con JNZ, 1 con JZ, 2 = MAPEO (no filtra: acumula p(i), la salida de la pieza en r4)
    JNZ r1, cb_pz
.else
    LD r1, r0, RV_PP
    JNZ r1, cb_pz
.endif
    LI r1, OP_JNZ
    JMP cb_pw
cb_pz:
    LI r1, OP_JZ
cb_pw:
    LI r2, 4
.if TECLADO
    LD r3, r0, RV_PP
    SEQI r3, 2
    JZ r3, cb_pn
    LI r2, 0                    ; mapeo: JNZ r0 nunca salta
cb_pn:
.endif
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, 1
    ST r1, r0, RV_ACC
.if TECLADO
    LD r2, r0, RV_PP
    SEQI r2, 2
    ADDI r2, 3                  ; elemento nuevo: r3 (el contador) o r4 (p(i)) en el mapeo
    ST r2, r0, RV_NEW
.else
    LI r1, 3
    ST r1, r0, RV_NEW
.endif
    LI r1, 5
    ST r1, r0, RV_TMP
    LD r1, r0, RV_O
    CALL set_lpc
    CALL comb_set
    LD r1, r0, V_LR
    ADDI r1, -1
    JZ r1, cb_ok                ; el resultado tiene que quedar en el acumulador (no pisar el contador)
    LI r1, 31
    ST r1, r0, PRO_N
    POP lr
    RET
cb_ok:
    CALL emit_comb
    LD r2, r0, PRO_N
    LD r1, r0, RV_J2
    SUB r2, r1
    ADDI r2, -1
    CALL patch_imm
    LI r1, OP_ADDI
    LI r2, 3
    LI r3, 0
    LI r4, 65535
    CALL emit_i
    LD r4, r0, PRO_N
    LI r1, 3
    SUB r1, r4
    MOV r4, r1
    LI r1, OP_JNZ
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LD r2, r0, PRO_N
    ADDI r2, -4
    LI r1, 3
    CALL patch_imm
    CALL emit_fin
    POP lr
    RET

enum_mapred:
    PUSH lr
    LD r1, r0, V_EN
    ADDI r1, -1
    ST r1, r0, RV_N
    SLTI r1, 2
    JNZ r1, emr_x
    LI r1, 0
    ST r1, r0, RV_F
emr_f:
    LD r1, r0, RV_F
    SEQI r1, RL_N
    JNZ r1, emr_fok
    LD r1, r0, RV_F
    CALL rl_cls
    ANDI r1, 1
    JZ r1, emr_fn
emr_fok:
    LI r1, 0
    ST r1, r0, RV_O
emr_o:
.if TECLADO
    LD r1, r0, RV_O             ; tk39: RV_O = RL_N (max) y RL_N+1 (min) son combinadores fijos, conmutativos
    SLTI r1, RL_N
    JNZ r1, emr_ol
    LI r1, 1
    ST r1, r0, RV_M
    CALL cand_mapred
    CALL probar_candidato
    JMP emr_on
emr_ol:
.endif
    LD r1, r0, RV_O
    CALL rl_cls
    ANDI r1, 2
    JZ r1, emr_on
    LI r1, 0
    ST r1, r0, RV_M
emr_m:
    CALL cand_mapred
    CALL probar_candidato
    LD r1, r0, RV_M
    ADDI r1, 1
    ST r1, r0, RV_M
    SLTI r1, 2
    JNZ r1, emr_m
emr_on:
    LD r1, r0, RV_O
    ADDI r1, 1
    ST r1, r0, RV_O
.if TECLADO
    SLTI r1, RL_N+2
.else
    SLTI r1, RL_N
.endif
    JNZ r1, emr_o
emr_fn:
    LD r1, r0, RV_F
    ADDI r1, 1
    ST r1, r0, RV_F
    SLTI r1, RL_N+1
    JNZ r1, emr_f
emr_x:
    POP lr
    RET

top_cero:                       ; r1 = 1 si algún candidato del top ya tiene error 0
    LI r3, TOPK
tc_l:
    ADDI r3, -1
    LD r1, r3, TOPE
    JZ r1, tc_si
    JNZ r3, tc_l
    LI r1, 0
    RET
tc_si:
    LI r1, 1
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
rl_ocupadas:                    ; r1 = cuántas entradas de P_RLIB están en uso
    LI r2, 0
    LI r3, 0
ro_l:
    MOV r4, r3
    MULI r4, RL_ENT
    LD r1, r4, P_RLIB
    JZ r1, ro_n
    ADDI r2, 1
ro_n:
    ADDI r3, 1
    MOV r1, r3
    SLTI r1, RL_N
    JNZ r1, ro_l
    MOV r1, r2
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

enum_pares:
    PUSH lr
    LD r1, r0, V_EN
    ADDI r1, -1
    ST r1, r0, RV_N
    SLTI r1, 3
    JNZ r1, epa_x
    LI r1, 0
    ST r1, r0, RV_ST
epa_s:
    LD r1, r0, RV_ST
    JZ r1, epa_go               ; la de vecinos siempre se prueba
    SEQI r1, 4
    JZ r1, epa_nt
    LD r1, r0, RV_N
    ADDI r1, -3
    JNZ r1, epa_sk              ; todos los pares solo existe con 3 entradas: ni se arma
epa_nt:
    CALL top_cero
    JNZ r1, epa_sk              ; ya hay un candidato sin error en el entrenamiento: no se busca más
epa_go:
    LI r1, 0
    ST r1, r0, RV_F
epa_f:
    LD r1, r0, RV_F
    CALL rl_cls
    ANDI r1, 4
    JZ r1, epa_fn
    LI r1, 0
    ST r1, r0, RV_M2
epa_m2:
    LI r1, 0
    ST r1, r0, RV_O
epa_o:
    LD r1, r0, RV_O
    CALL rl_cls
    ANDI r1, 2
    JZ r1, epa_on
    LI r1, 0
    ST r1, r0, RV_M
epa_m:
    CALL cand_pares
    CALL probar_candidato
    LD r1, r0, RV_M
    ADDI r1, 1
    ST r1, r0, RV_M
    SLTI r1, 2
    JNZ r1, epa_m
epa_on:
    LD r1, r0, RV_O
    ADDI r1, 1
    ST r1, r0, RV_O
    SLTI r1, RL_N
    JNZ r1, epa_o
    LD r1, r0, RV_M2
    ADDI r1, 1
    ST r1, r0, RV_M2
    SLTI r1, 2
    JNZ r1, epa_m2
epa_fn:
    LD r1, r0, RV_F
    ADDI r1, 1
    ST r1, r0, RV_F
    SLTI r1, RL_N
    JNZ r1, epa_f
epa_sk:
    LD r1, r0, RV_ST
    ADDI r1, 1
    ST r1, r0, RV_ST
    SLTI r1, 5
    JNZ r1, epa_s
epa_x:
    POP lr
    RET

enum_bucle:
    PUSH lr
    LD r1, r0, V_EN
    ADDI r1, -1
    SEQI r1, 1
    JZ r1, eb_x
    LI r1, 0
    ST r1, r0, RV_F
eb_f:
    LD r1, r0, RV_F
    CALL rl_cls
    ANDI r1, 1
    JZ r1, eb_fn
    LI r1, 0
    ST r1, r0, RV_O
eb_o:
    LD r1, r0, RV_O
    CALL rl_cls
    ANDI r1, 2
    JZ r1, eb_on
    LI r1, 0
    ST r1, r0, RV_M
eb_m:
    LI r1, 0
    ST r1, r0, RV_PP
eb_p:
    LI r1, 0
    ST r1, r0, RV_Y
eb_y:
    CALL cand_bucle
    CALL probar_candidato
    LD r1, r0, RV_Y
    ADDI r1, 1
    ST r1, r0, RV_Y
    SLTI r1, 2
    JNZ r1, eb_y
    LD r1, r0, RV_PP
    ADDI r1, 1
    ST r1, r0, RV_PP
.if TECLADO
    SLTI r1, 3                  ; tk37: tambien el modo mapeo (PP = 2)
.else
    SLTI r1, 2
.endif
    JNZ r1, eb_p
    LD r1, r0, RV_M
    ADDI r1, 1
    ST r1, r0, RV_M
    SLTI r1, 2
    JNZ r1, eb_m
eb_on:
    LD r1, r0, RV_O
    ADDI r1, 1
    ST r1, r0, RV_O
    SLTI r1, RL_N
    JNZ r1, eb_o
eb_fn:
    LD r1, r0, RV_F
    ADDI r1, 1
    ST r1, r0, RV_F
    SLTI r1, RL_N
    JNZ r1, eb_f
eb_x:
    POP lr
    RET


.if TECLADO
; ---- SI/ENTONCES (solo modo teclado): c7 = (cond sobre a y b) ? A : B, todo en UN módulo de <= 12 palabras.
;      cond: 0 a<b, 1 b<a, 2 a==b.   Opciones (para A y para B):
;      0 = a, 1 = b, 2 = cero, 3..14 = a OP b (las 12 operaciones), 15..26 = b OP a (se saltan las conmutativas).
;      Cubre |a-b| (a<b ? b-a : a-b), max(a-b,0) (a<b ? 0 : a-b), y todo lo que antes hacía "orden".
;      LD r1,a ; LD r2,b ; MOV r3,.. ; SLT/SEQ r3,.. ; (B -> r4) ; JZ r3,largo(A) ; (A -> r4) ; ST r4 ; RET
.equ RV_OA, VARS+212             ; opción A que se prueba
.equ RV_OB, VARS+213             ; opción B que se prueba
.equ RV_CO, VARS+214             ; opción que se está emitiendo
.equ CD_NOPC, 27                 ; cantidad de opciones
.equ CD_CMT, 2109                ; máscara de operaciones conmutativas (ADD MUL XOR AND OR SEQ)

cd_red:                         ; r1 = opción -> r1 = 1 si es redundante (b OP a con OP conmutativa)
    MOV r2, r1
    SLTI r2, 15
    JZ r2, cdr_a
    LI r1, 0
    RET
cdr_a:
    ADDI r1, -15
    LI r2, CD_CMT
    SHR r2, r1
    ANDI r2, 1
    MOV r1, r2
    RET

cd_opt:                         ; r1 = opción -> emite el cálculo de r4
    PUSH lr
    ST r1, r0, RV_CO
    SEQI r1, 0
    JNZ r1, cdo_0
    LD r1, r0, RV_CO
    SEQI r1, 1
    JNZ r1, cdo_1
    LD r1, r0, RV_CO
    SEQI r1, 2
    JNZ r1, cdo_2
    LD r1, r0, RV_CO
    SLTI r1, 15
    JNZ r1, cdo_ab
    LI r1, OP_MOV               ; b OP a:  MOV r4,r2 ; OP r4,r1
    LI r2, 4
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LD r1, r0, RV_CO
    ADDI r1, -15
    LD r1, r1, ALUOPS
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    JMP cdo_x
cdo_ab:                         ; a OP b:  MOV r4,r1 ; OP r4,r2
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r1, r0, RV_CO
    ADDI r1, -3
    LD r1, r1, ALUOPS
    LI r2, 4
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP cdo_x
cdo_0:
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    JMP cdo_x
cdo_1:
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP cdo_x
cdo_2:
    LI r1, OP_LI
    LI r2, 4
    LI r3, 0
    LI r4, 0
    CALL emit_i
cdo_x:
    POP lr
    RET

cand_cond:                      ; a = RV_I, b = RV_J2, cond = RV_M, A = RV_OA, B = RV_OB
    PUSH lr
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LD r4, r0, RV_I
    ADDI r4, CH
    CALL emit_i
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    LD r4, r0, RV_J2
    ADDI r4, CH
    CALL emit_i
    LD r1, r0, RV_M
    SEQI r1, 0
    JNZ r1, cdc_0
    LD r1, r0, RV_M
    SEQI r1, 1
    JNZ r1, cdc_1
    LI r1, OP_MOV               ; a == b
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_SEQ
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP cdc_b
cdc_0:                          ; a < b
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP cdc_b
cdc_1:                          ; b < a
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
cdc_b:
    LD r1, r0, RV_OB
    CALL cd_opt
    LD r1, r0, RV_OA            ; largo de A: 1 palabra si la opción < 3, si no 2
    SLTI r1, 3
    LI r4, 2
    SUB r4, r1
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LD r1, r0, RV_OA
    CALL cd_opt
    LI r1, OP_ST
    LI r2, 4
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    POP lr
    RET

enum_cond:                      ; todos los pares de entradas (a < b) x 3 condiciones x opciones A x opciones B
    PUSH lr
    LD r1, r0, V_EN
    ADDI r1, -1
    ST r1, r0, RV_N
    SLTI r1, 2
    JNZ r1, ecd_x
    LI r1, 0
    ST r1, r0, RV_I
ecd_a:
    LD r1, r0, RV_I
    ADDI r1, 1
    ST r1, r0, RV_J2
ecd_b:
    LD r1, r0, RV_J2
    LD r2, r0, RV_N
    SLT r1, r2
    JZ r1, ecd_an
    LI r1, 0
    ST r1, r0, RV_M
ecd_c:
    LI r1, 0
    ST r1, r0, RV_OA
ecd_oa:
    LD r1, r0, RV_OA
    CALL cd_red
    JNZ r1, ecd_oan
    LI r1, 0
    ST r1, r0, RV_OB
ecd_ob:
    LD r1, r0, RV_OB
    LD r2, r0, RV_OA
    SEQ r1, r2
    JNZ r1, ecd_obn
    LD r1, r0, RV_OB
    CALL cd_red
    JNZ r1, ecd_obn
    CALL cand_cond
    CALL probar_candidato
ecd_obn:
    LD r1, r0, RV_OB
    ADDI r1, 1
    ST r1, r0, RV_OB
    SLTI r1, CD_NOPC
    JNZ r1, ecd_ob
ecd_oan:
    LD r1, r0, RV_OA
    ADDI r1, 1
    ST r1, r0, RV_OA
    SLTI r1, CD_NOPC
    JNZ r1, ecd_oa
    LD r1, r0, RV_M
    ADDI r1, 1
    ST r1, r0, RV_M
    SLTI r1, 3
    JNZ r1, ecd_c
    LD r1, r0, RV_J2
    ADDI r1, 1
    ST r1, r0, RV_J2
    JMP ecd_b
ecd_an:
    LD r1, r0, RV_I
    ADDI r1, 1
    ST r1, r0, RV_I
    LD r2, r0, RV_N
    ADDI r2, -1
    SLT r1, r2
    JNZ r1, ecd_a
ecd_x:
    POP lr
    RET
.endif

enum_lev:
    PUSH lr
    CALL enum_mapred
    CALL enum_pares
    CALL enum_bucle
.if TECLADO
    CALL enum_cond
.endif
    POP lr
    RET

; ---- guardar en P_RLIB la cadena recién resuelta si es una pieza limpia (1-2 slots de 5 palabras, solo c0..c(nin-1)) ----
rl_canal:                       ; r1 = imm de un LD, r2 = 1 si se permite c7 -> r1 = 1 si el canal vale (entrada < nin, o c7 permitido)
    ANDI r1, 65535
    ADDI r1, 0-CH
    ANDI r1, 65535
    MOV r3, r1
    SEQI r3, 7
    JZ r3, rk_n
    MOV r1, r2
    RET
rk_n:
    LD r4, r0, RV_N
    SLT r1, r4
    RET

rlib_guardar:
    PUSH lr
.if TECLADO
    ST r0, r0, RL_FORMA         ; tk49: lo que paso con la regla (tks_ok lo dice)
    ST r0, r0, RL_DUP
    ST r0, r0, RL_CAMBIO
    ST r0, r0, RL_OLVIDO
.endif
    LD r1, r0, P_MIS
    SLTI r1, RL_DESDE
    JNZ r1, rg_x
    CALL base_mision
    LD r1, r1, 1
    ST r1, r0, RV_N
    ADDI r1, -1
    SLTI r1, 2
    JZ r1, rg_x                 ; solo 1 o 2 entradas
    LI r1, 0
    ST r1, r0, RV_NS
    LI r2, 12
rg_z:
    ADDI r2, -1
    ST r1, r2, RV_E
    JNZ r2, rg_z
    ST r1, r0, RV_K
rg_l:
    LD r1, r0, RV_K
    SLTI r1, NSLOT
    JZ r1, rg_ch
    LD r1, r0, RV_K
    LD r2, r1, P_EST
    JZ r2, rg_n
    LD r2, r0, RV_NS
    SLTI r2, 2
    JZ r2, rg_x                 ; ya hay 2 slots: con 3 no se guarda
    LD r1, r0, RV_K
    LD r2, r1, P_NC
    ADDI r2, -5
    JNZ r2, rg_x
    SHLI r1, 4
    ADDI r1, P_MODS
    ST r1, r0, RV_P             ; r = módulo
    LD r2, r1, 0
    SHRI r2, 16
    LI r3, OP_LD
    SHLI r3, 8
    ADDI r3, 16
    SUB r2, r3
    JNZ r2, rg_x                ; w0 = LD r1, r0, imm
    LD r2, r1, 1
    SHRI r2, 16
    LD r3, r0, RV_P
    LD r3, r3, 1
    SHRI r3, 24
    SEQI r3, OP_LI
    JZ r3, rg_w1d
    LI r3, OP_LI
    JMP rg_w1c
rg_w1d:
    LI r3, OP_LD
rg_w1c:
    SHLI r3, 8
    ADDI r3, 32
    SUB r2, r3
    JNZ r2, rg_x                ; w1 = LI r2,k | LD r2,r0,c
    LD r1, r0, RV_P
    LD r2, r1, 2
    MOV r3, r2
    ANDI r3, 65535
    JNZ r3, rg_x
    MOV r3, r2
    SHRI r3, 16
    ANDI r3, 255
    ADDI r3, -18
    JNZ r3, rg_x                ; w2 = OP r1, r2
    SHRI r2, 24
    MOV r3, r2
    SLTI r3, 4
    JNZ r3, rg_x
    SLTI r2, 16
    JZ r2, rg_x                 ; opcode 4..15
    LD r1, r0, RV_P
    LD r2, r1, 3
    LI r3, OP_ST
    SHLI r3, 24
    LI r4, 1
    SHLI r4, 20
    OR r3, r4
    ADDI r3, CH+7
    SUB r2, r3
    JNZ r2, rg_x
    LD r2, r1, 4
    LI r3, OP_RET
    SHLI r3, 24
    SUB r2, r3
    JNZ r2, rg_x
    ; canales: origen (w0) y operando (w1 si es LD); c7 solo desde el 2º slot
    LD r2, r0, RV_NS
    MOV r4, r2                  ; r4 = 0 en el 1er slot, 1 en el 2º
    LD r1, r0, RV_P
    LD r1, r1, 0
    MOV r2, r4
    CALL rl_canal
    JZ r1, rg_x
    LD r1, r0, RV_P
    LD r2, r1, 1
    MOV r3, r2
    SHRI r3, 24
    SEQI r3, OP_LI
    JNZ r3, rg_cp
    MOV r1, r2
    LI r2, 0                    ; el operando nunca puede ser c7 (el valor ya está en el registro)
    CALL rl_canal
    JZ r1, rg_x
rg_cp:
    LD r1, r0, RV_NS            ; copiar las 5 palabras a RV_E + 2 + 5*ns
    MULI r1, 5
    ADDI r1, RV_E+2
    MOV r2, r1
    LD r1, r0, RV_P
    LI r3, 5
    CALL copiar
    LD r1, r0, RV_NS
    ADDI r1, 1
    ST r1, r0, RV_NS
rg_n:
    LD r1, r0, RV_K
    ADDI r1, 1
    ST r1, r0, RV_K
    JMP rg_l
rg_ch:
    LD r1, r0, RV_NS
    JZ r1, rg_x
.if TECLADO
    ST r1, r0, RL_FORMA         ; tk49: la cadena tiene la plantilla de 1-2 slots
.endif
    ST r1, r0, RV_E
    LD r1, r0, RV_N
    ST r1, r0, RV_E+1
    LI r1, 0
    ST r1, r0, RV_K
rg_d:                           ; ¿ya está? ; y primer hueco
    LD r1, r0, RV_K
    MULI r1, RL_ENT
    ADDI r1, P_RLIB
    LD r2, r1, 0
    JZ r2, rg_ins               ; hueco: se inserta aquí
    LI r2, RV_E
    LI r3, 12
    CALL iguales
.if TECLADO
    JNZ r1, rg_dup              ; tk49: ya estaba (si es aprendida, pasa a ser la mas reciente)
.else
    JNZ r1, rg_x
.endif
    LD r1, r0, RV_K
    ADDI r1, 1
    ST r1, r0, RV_K
    SLTI r1, RL_N
    JNZ r1, rg_d
.if TECLADO
    JMP rg_olv                  ; tk49: llena (y no estaba repetida): se olvida la que hacia mas que no se usaba
.endif
    JMP rg_x                    ; tabla llena: no se evicta
rg_ins:
    LD r2, r0, RV_K
    MULI r2, RL_ENT
    ADDI r2, P_RLIB
    LI r1, RV_E
    LI r3, 12
    CALL copiar
rg_x:
    POP lr
    RET

rl_slot:                        ; r1 = dst, r2 = imm de w0 (CH+s), r3 = opcode de w1 (LD|LI), r4 = imm de w1, r5 = opcode ALU
    PUSH lr
    ST r1, r0, RV_P
    ST r3, r0, RV_OR
    ST r4, r0, RV_S
    ST r5, r0, RV_T1
    MOV r4, r2
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    LD r2, r0, RV_P
    ST r1, r2, 0
    LD r1, r0, RV_OR
    LI r2, 2
    LI r3, 0
    LD r4, r0, RV_S
    CALL armar
    LD r2, r0, RV_P
    ST r1, r2, 1
    LD r1, r0, RV_T1
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    LD r2, r0, RV_P
    ST r1, r2, 2
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    LD r2, r0, RV_P
    ST r1, r2, 3
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    LD r2, r0, RV_P
    ST r1, r2, 4
    POP lr
    RET

rlib_semillas:                  ; piezas básicas sembradas al nacer: "c1 SLT c0" y su negación (c1 SLT c0 ; c7 SEQ 0)
    PUSH lr
    LI r1, 1
    ST r1, r0, P_RLIB
    LI r1, 2
    ST r1, r0, P_RLIB+1
    LI r1, P_RLIB+2
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_SLT
    CALL rl_slot
    LI r1, 2
    ST r1, r0, P_RLIB+RL_ENT
    LI r1, 2
    ST r1, r0, P_RLIB+RL_ENT+1
    LI r1, P_RLIB+RL_ENT+2
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_SLT
    CALL rl_slot
    LI r1, P_RLIB+RL_ENT+7
    LI r2, CH+7
    LI r3, OP_LI
    LI r4, 0
    LI r5, OP_SEQ
    CALL rl_slot
    LI r1, 1                    ; "c1 SEQ c0" (igual)
    ST r1, r0, P_RLIB+24
    LI r1, 2
    ST r1, r0, P_RLIB+25
    LI r1, P_RLIB+26
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_SEQ
    CALL rl_slot
    LI r1, 2                    ; su negación (distinto)
    ST r1, r0, P_RLIB+36
    LI r1, 2
    ST r1, r0, P_RLIB+37
    LI r1, P_RLIB+38
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_SEQ
    CALL rl_slot
    LI r1, P_RLIB+43
    LI r2, CH+7
    LI r3, OP_LI
    LI r4, 0
    LI r5, OP_SEQ
    CALL rl_slot
    POP lr
    RET

.equ V_GL,      VARS+194         ; 1 = esta receta empieza con una pieza levantada
.equ V_GLK,     VARS+195         ; 0 MAPRED, 1 PARES, 2 BUCLE
.equ V_GLR,     VARS+196
.equ V_ELIM,     VARS+199         ; cota de error: eval_rango corta cuando el error parcial ya no puede entrar al top (0 = sin cota)
.equ RV_ST,     VARS+197         ; estencila de PARES: 0 vecinos, 1 salto de 2, 2 contra la primera, 3 contra la última, 4 todos los pares (solo nin=3)
.equ RV_NT,     VARS+198         ; cantidad de términos
.equ RV_TT,     VARS+215         ; hasta 6 pares (a,b)

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
gen_pick:                       ; r1 = máscara de clase -> r1 = índice de una pieza de P_RLIB de esa clase, o 255 si no hay (16 intentos)
    PUSH lr
    ST r1, r0, V_GLR
    LI r2, 16
gp_l:
    ST r2, r0, RV_T1
    LI r3, RL_N
    CALL rand_n
    ST r1, r0, RV_P
    CALL rl_cls
    LD r2, r0, V_GLR
    AND r1, r2
    JNZ r1, gp_ok
    LD r2, r0, RV_T1
    ADDI r2, -1
    JNZ r2, gp_l
    LI r1, 255
    POP lr
    RET
gp_ok:
    LD r1, r0, RV_P
    POP lr
    RET

gen_lev_plan:
    PUSH lr
    LI r1, 0
    ST r1, r0, V_GL
    LD r1, r0, V_GT
    SLTI r1, 8
    JZ r1, glp_x
    LI r3, 2
    CALL rand_n
    JNZ r1, glp_x
    LI r3, 3
    CALL rand_n
    ST r1, r0, V_GLK
    LI r1, 2
    LD r2, r0, V_GLK
    SEQI r2, 2
    JNZ r2, glp_b               ; BUCLE: 1 entrada
    LD r2, r0, V_GLK
    JNZ r2, glp_3               ; PARES: 3 entradas
    LI r3, 2
    CALL rand_n
    ADDI r1, 2                  ; MAPRED: 2 o 3
    JMP glp_n
glp_3:
    LI r1, 3
    JMP glp_n
glp_b:
    LI r1, 1
glp_n:
    ST r1, r0, RV_N
    LI r3, 2
    CALL rand_n
    ST r1, r0, RV_M
    LI r3, 2
    CALL rand_n
    ST r1, r0, RV_M2
    LI r3, 2
    CALL rand_n
    ST r1, r0, RV_PP
    LI r3, 2
    CALL rand_n
    ST r1, r0, RV_Y
    LI r3, 5
    CALL rand_n
    ST r1, r0, RV_ST
    LI r1, 2
    CALL gen_pick               ; op2: binaria de 1 slot
    ST r1, r0, RV_O
    ADDI r1, -255
    JZ r1, glp_x
    LD r1, r0, V_GLK
    SEQI r1, 2
    JZ r1, glp_np
    LI r1, 1                    ; BUCLE: filtro unario
    CALL gen_pick
    ST r1, r0, RV_F
    JMP glp_c
glp_np:
    LD r1, r0, V_GLK
    JZ r1, glp_mr
    LI r1, 4                    ; PARES: f2 binaria
    CALL gen_pick
    ST r1, r0, RV_F
    JMP glp_c
glp_mr:
    LI r1, RL_N                 ; MAPRED: identidad, o una unaria si hay y sale el 50%
    ST r1, r0, RV_F
    LI r3, 2
    CALL rand_n
    JZ r1, glp_ok
    LI r1, 1
    CALL gen_pick
    MOV r2, r1
    ADDI r2, -255
    JZ r2, glp_ok
    ST r1, r0, RV_F
    JMP glp_ok
glp_c:
    LD r1, r0, RV_F
    ADDI r1, -255
    JZ r1, glp_x                ; falta una pieza: se cae a receta normal
glp_ok:
    LD r1, r0, RV_N
    ST r1, r0, V_GN
    LI r1, 1
    ST r1, r0, V_GL
glp_x:
    POP lr
    RET

gen_lev_emit:                   ; arma en PRO el primer módulo de la receta con el operador elegido
    PUSH lr
    LD r1, r0, V_GLK
    JZ r1, gle_m
    SEQI r1, 1
    JNZ r1, gle_p
    CALL cand_bucle
    POP lr
    RET
gle_m:
    CALL cand_mapred
    POP lr
    RET
gle_p:
    CALL cand_pares
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

IMMOP:      .word OP_ADDI, OP_ADDI, OP_MULI, OP_ANDI, OP_ORI, OP_XORI, OP_SHLI, OP_SHRI, OP_MODI, OP_SLTI, OP_SEQI, OP_DIVI
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
enum_fold:                      ; todos los acumuladores: A (entrada) x B (entrada o constante 0..3) x op x NO x acc
    PUSH lr
    LI r1, 0
    ST r1, r0, V_FA
ef_a:
    LI r1, 0
    ST r1, r0, V_FB
ef_b:
    LD r1, r0, V_FB
    MOV r2, r1
    SLTI r2, 7
    JZ r2, ef_ok                ; constante: siempre
    LD r2, r0, V_EN
    ADDI r2, -1                 ; nin
    SLT r1, r2
    JZ r1, ef_bn                ; un canal que no es entrada: se salta
ef_ok:
    LI r1, 0
    ST r1, r0, V_FO
ef_o:
    LI r1, 0
    ST r1, r0, V_FN
ef_n:
    LI r1, 0
    ST r1, r0, V_FC
ef_c:
    CALL cand_fold
    CALL probar_candidato
    LD r1, r0, V_FC
    ADDI r1, 1
    ST r1, r0, V_FC
    SLTI r1, 4
    JNZ r1, ef_c
    LD r1, r0, V_FN
    ADDI r1, 1
    ST r1, r0, V_FN
    SLTI r1, 2
    JNZ r1, ef_n
    LD r1, r0, V_FO
    ADDI r1, 1
    ST r1, r0, V_FO
    SLTI r1, 8
    JNZ r1, ef_o
ef_bn:
    LD r1, r0, V_FB
    ADDI r1, 1
    ST r1, r0, V_FB
    SLTI r1, 11
    JNZ r1, ef_b
    LD r1, r0, V_FA
    ADDI r1, 1
    ST r1, r0, V_FA
    LD r2, r0, V_EN
    ADDI r2, -1
    SLT r1, r2
    JNZ r1, ef_a
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
enum_suma:                      ; (solo MODO=0, misiones de 4 entradas)  c7 = f(c0)+f(c1)+f(c2)+f(c3),  f = OPI k  -> módulo de 13 palabras
    PUSH lr
    LI r1, MODO
    JNZ r1, es_x
    LD r1, r0, V_EN
    ADDI r1, -1
    SEQI r1, 4
    JZ r1, es_x
    LI r1, 0
    ST r1, r0, V_FA
es_l:
    CALL cand_suma
    CALL probar_candidato
    LD r1, r0, V_FA
    ADDI r1, 1
    ST r1, r0, V_FA
    SLTI r1, 12
    JNZ r1, es_l
es_x:
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
cand_suma:                      ; arma en PRO:  r2 = f(c0) ; r1 = f(ci) ; r2 += r1 (i=1..3) ; c7 = r2 ; RET
    PUSH lr
    LD r1, r0, V_FA
    SHLI r1, 1
    ST r1, r0, V_FN
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    LI r4, CH
    CALL armar
    ST r1, r0, PRO_W
    LD r2, r0, V_FN
    LD r1, r2, SUMA_T
    LD r4, r2, SUMA_T+1
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, 1
    ST r1, r0, V_FC
cs_i:
    LD r1, r0, V_FC
    MULI r1, 3
    ADDI r1, -1
    ST r1, r0, V_FB             ; índice de palabra de este término
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LD r4, r0, V_FC
    ADDI r4, CH
    CALL armar
    LD r5, r0, V_FB
    ST r1, r5, PRO_W
    LD r2, r0, V_FN
    LD r1, r2, SUMA_T
    LD r4, r2, SUMA_T+1
    LI r2, 1
    LI r3, 0
    CALL armar
    LD r5, r0, V_FB
    ST r1, r5, PRO_W+1
    LI r1, OP_ADD
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL armar
    LD r5, r0, V_FB
    ST r1, r5, PRO_W+2
    LD r1, r0, V_FC
    ADDI r1, 1
    ST r1, r0, V_FC
    SLTI r1, 4
    JNZ r1, cs_i
    LI r1, OP_ST
    LI r2, 2
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W+11
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+12
    LI r1, 13
    ST r1, r0, PRO_N
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
SUMA_T: .word OP_ANDI, 1, OP_SEQI, 0, OP_SEQI, 1, OP_SEQI, 2, OP_SEQI, 3, OP_SLTI, 1
        .word OP_SLTI, 2, OP_SLTI, 3, OP_SLTI, 4, OP_SLTI, 5, OP_SLTI, 6, OP_SLTI, 8
.endif

.ifnot MODO
imprimir_lev:                   ; (continúa dentro de imprimir_modulo) módulo armado por el levantamiento
.if TECLADO
    CALL si_leer                ; tk47: ¿es un si/entonces (td_cond1, td_cond2, enum_cond)? -> se muestra legible
    JZ r1, imprimir_si
.endif
    CALL put_prefijo
    LI r1, str_lev
    CALL puts
    LD r2, r0, V_TMP
    LD r1, r2, P_NC
    CALL putn
    LI r1, str_lev2
    CALL puts
    CALL putnl
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
imprimir_suma:                  ; (continúa dentro de imprimir_modulo)
    CALL put_prefijo
    LI r1, str_suma
    CALL puts
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LD r1, r2, 1
    SHRI r1, 24
    ADDI r1, -11                ; ANDI/SEQI/SLTI -> AND/SEQ/SLT
    CALL nombre_op
    CALL puts
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    ANDI r1, 65535
    CALL putn
    LI r1, 41
    CALL putc
    CALL putnl
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
enum_bf:                        ; todos los bucles filtrados: inicial (0/1) x contador x máscara (1/3) x polaridad x operación
    PUSH lr
    LI r1, 0
    ST r1, r0, V_FA
bf_a:
    LI r1, 0
    ST r1, r0, V_FB
bf_b:
    LI r1, 0
    ST r1, r0, V_FO
bf_o:
    LI r1, 0
    ST r1, r0, V_FN
bf_n:
    LI r1, 0
    ST r1, r0, V_FC
bf_c:
    CALL cand_bf
    CALL probar_candidato
    LD r1, r0, V_FC
    ADDI r1, 1
    ST r1, r0, V_FC
    SLTI r1, 3
    JNZ r1, bf_c
    LD r1, r0, V_FN
    ADDI r1, 1
    ST r1, r0, V_FN
    SLTI r1, 2
    JNZ r1, bf_n
    LD r1, r0, V_FO
    ADDI r1, 1
    ST r1, r0, V_FO
    SLTI r1, 2
    JNZ r1, bf_o
    LD r1, r0, V_FB
    ADDI r1, 1
    ST r1, r0, V_FB
    LD r2, r0, V_EN
    ADDI r2, -1
    SLT r1, r2
    JNZ r1, bf_b
    LD r1, r0, V_FA
    ADDI r1, 1
    ST r1, r0, V_FA
    SLTI r1, 2
    JNZ r1, bf_a
    POP lr
    RET
.endif

mejor_extension:                ; prueba TODAS las extensiones simples y deja una de las mejores en V_EBW
    PUSH lr
.if TECLADO
    CALL tk_reloj               ; tk47: sin tiempo, ninguna extension (construir_voraz se detiene)
    JZ r1, mex_go
    LIW r1, 0x7FFFFFFF
    ST r1, r0, V_EBEST
    POP lr
    RET
mex_go:
.endif
    LIW r1, 0x7FFFFFFF
    LI r3, TOPK
mex_i:
    ADDI r3, -1
    ST r1, r3, TOPE
    JNZ r3, mex_i
    CALL base_mision
    LD r2, r1, 1
    ADDI r2, 1
    ST r2, r0, V_EN            ; fuentes posibles: la salida c7 y cada entrada
    LI r1, 0
    ST r1, r0, V_ES
me_s:
    LI r1, 0
    ST r1, r0, V_EO
me_o:
    LI r1, 0
    ST r1, r0, V_EP2
me_p:                           ; módulo de cadena:  LD r1,fuente ; operando ; OP ; ST c7 ; RET
    CALL cand_cadena
    CALL probar_candidato
    LD r1, r0, V_EP2
    ADDI r1, 1
    ST r1, r0, V_EP2
    SLTI r1, 12
    JNZ r1, me_p
    LD r1, r0, V_EO
    ADDI r1, 1
.if TECLADO
    MOV r2, r1
    SEQI r2, 11
    JZ r2, mek_n
    LD r2, r0, TK_KM
    JNZ r2, mek_n
    LI r1, 23                   ; primera búsqueda: tras la constante 3 sigue c7 (se saltan las constantes 4..15)
mek_n:
.endif
    ST r1, r0, V_EO
.if TECLADO
    SLTI r1, 24                 ; (en modo teclado: operandos 0..6 canales, 7..22 constantes 0..15, 23 = c7)
.else
    SLTI r1, 11
.endif
    JNZ r1, me_o
    LD r1, r0, V_ES
    ADDI r1, 1
    ST r1, r0, V_ES
    LD r2, r0, V_EN
    SLT r1, r2
    JNZ r1, me_s
    LI r1, 0                    ; ---- selectores: fuente A, fuente B, máximo o mínimo
    ST r1, r0, V_ES
me_a:
    LI r1, 0
    ST r1, r0, V_EO
me_b:
    LD r1, r0, V_ES
    LD r2, r0, V_EO
    SUB r1, r2
    JZ r1, me_bn                ; A == B no tiene sentido
    LI r1, 0
    ST r1, r0, V_EP2
me_m:
    CALL cand_selector
    CALL probar_candidato
    LD r1, r0, V_EP2
    ADDI r1, 1
    ST r1, r0, V_EP2
    SLTI r1, 2
    JNZ r1, me_m
me_bn:
    LD r1, r0, V_EO
    ADDI r1, 1
    ST r1, r0, V_EO
    LD r2, r0, V_EN
    SLT r1, r2
    JNZ r1, me_b
    LD r1, r0, V_ES
    ADDI r1, 1
    ST r1, r0, V_ES
    LD r2, r0, V_EN
    SLT r1, r2
    JNZ r1, me_a
    LD r1, r0, V_PLANT
    JZ r1, me_np
.ifnot MODO
    CALL enum_lev               ; levantamiento: piezas ya resueltas (P_RLIB) compuestas por MAPRED / PARES / BUCLE
.else
    CALL enum_fold              ; acumuladores
    CALL enum_bf                ; bucles filtrados
    CALL enum_suma              ; suma de f(cada entrada) en un solo módulo
.endif
me_np:
    CALL elegir_top
    POP lr
    RET

slot_libre:                     ; primer slot vacío (o el elegido si no queda ninguno)
    LI r1, 0
sl_l:
    LD r2, r1, P_EST
    JZ r2, sl_ok
    ADDI r1, 1
    MOV r3, r1
    SLTI r3, NSLOT
    JNZ r3, sl_l
    LD r1, r0, V_SLOT
sl_ok:
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
modulo_fresco:
    PUSH lr
    LI r1, 5
    ST r1, r0, PRO_N
    LI r3, 4
    CALL rand_n                 ; origen: 25% entrada (c0), 25% salida (c7), 50% al azar
    JNZ r1, mf_s1
    CALL rand_in                ; una de las ENTRADAS de la misión
    JMP mf_s3
mf_s1:
    SEQI r1, 1
    JZ r1, mf_s2
    LI r1, 7
    JMP mf_s3
mf_s2:
    LI r3, 8
    CALL rand_n
mf_s3:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W
    LI r3, 2
    CALL rand_n
    JZ r1, mf_k
    LI r3, 2                    ; operando-canal: 50% la entrada (c0), 50% al azar
    CALL rand_n
    JZ r1, mf_c0
    LI r3, 8
    CALL rand_n
    JMP mf_c1
mf_c0:
    CALL rand_in
mf_c1:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_LD
    JMP mf_w1
mf_k:
    LI r3, 16
    CALL rand_n
    ADDI r1, 1
    MOV r4, r1
    LI r1, OP_LI
mf_w1:
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+1
    CALL elegir_op
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+2
    LI r3, 2
    CALL rand_n                 ; destino: 50% salida (c7), 50% al azar
    JNZ r1, mf_d1
    LI r1, 7
    JMP mf_d2
mf_d1:
    LI r3, 7
    CALL rand_n
    ADDI r1, 1
mf_d2:
    ADDI r1, CH
    MOV r4, r1
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+4
    POP lr
    RET

elegir_tipo:                    ; ruleta según los pesos aprendidos -> r1 = tipo
    PUSH lr
    LI r2, 0
    LI r3, 0
et_s:
    LD r4, r3, P_PESOS
    ADD r2, r4
    ADDI r3, 1
    MOV r5, r3
    SLTI r5, NKIND
    JNZ r5, et_s
    MOV r3, r2
    CALL rand_n
    LI r3, 0
et_f:
    LD r4, r3, P_PESOS
    MOV r5, r1
    SLT r5, r4
    JNZ r5, et_ok
    SUB r1, r4
    ADDI r3, 1
    JMP et_f
et_ok:
    MOV r1, r3
    POP lr
    RET

normalizar_pesos:               ; si la suma pasa de 100, se divide a la mitad
    LI r2, 0
    LI r3, 0
np_s:
    LD r4, r3, P_PESOS
    ADD r2, r4
    ADDI r3, 1
    MOV r5, r3
    SLTI r5, NKIND
    JNZ r5, np_s
    SLTI r2, 101
    JNZ r2, np_f
    LI r3, 0
np_h:
    LD r4, r3, P_PESOS
    ADDI r4, 1
    SHRI r4, 1
    MOV r5, r4
    SLTI r5, PESO_MIN
    JZ r5, np_ok
    LI r4, PESO_MIN
np_ok:
    ST r4, r3, P_PESOS
    ADDI r3, 1
    MOV r5, r3
    SLTI r5, NKIND
    JNZ r5, np_h
np_f:
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

; =====================================================================
;  INSTALADOR / SELECTOR
; =====================================================================
aplicar:                        ; verifica la propuesta y, si pasa, la instala -> r1 = 0 o código
    PUSH lr
    LD r1, r0, V_KIND
    SEQI r1, 7
    JNZ r1, ap_del
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, ap_fin
    LD r1, r0, V_DOS
    JZ r1, ap_go
    LI r1, PRO2_W               ; propuesta doble: las dos partes se verifican ANTES de instalar nada
    LD r2, r0, PRO2_N
    CALL verificar
    JNZ r1, ap_fin
ap_go:
    LD r1, r0, V_SLOT
    LD r2, r1, P_EST
    ST r2, r0, V_OLD_EST
    LD r2, r1, P_NC
    ST r2, r0, V_OLD_NC
    SHLI r1, 4
    ADDI r1, P_MODS
    LI r2, BACKUP
    LI r3, 16
    CALL copiar
    LI r1, PRO_W
    LD r2, r0, V_SLOT
    SHLI r2, 4
    ADDI r2, P_MODS
    LD r3, r0, PRO_N
    CALL copiar
    LD r2, r0, V_SLOT
    LI r1, 1
    ST r1, r2, P_EST
    LD r1, r0, PRO_N
    ST r1, r2, P_NC
    LD r1, r0, V_DOS
    JZ r1, ap_ok
    LD r1, r0, V_SLOT2
    LD r2, r1, P_EST
    ST r2, r0, V_OLD_EST2
    LD r2, r1, P_NC
    ST r2, r0, V_OLD_NC2
    SHLI r1, 4
    ADDI r1, P_MODS
    LI r2, BACKUP2
    LI r3, 16
    CALL copiar
    LI r1, PRO2_W
    LD r2, r0, V_SLOT2
    SHLI r2, 4
    ADDI r2, P_MODS
    LD r3, r0, PRO2_N
    CALL copiar
    LD r2, r0, V_SLOT2
    LI r1, 1
    ST r1, r2, P_EST
    LD r1, r0, PRO2_N
    ST r1, r2, P_NC
ap_ok:
    LI r1, 0
ap_fin:
    POP lr
    RET
ap_del:                         ; quitar el módulo del slot (con copia para poder revertir)
    LD r1, r0, V_SLOT
    LD r2, r1, P_EST
    ST r2, r0, V_OLD_EST
    LD r2, r1, P_NC
    ST r2, r0, V_OLD_NC
    SHLI r1, 4
    ADDI r1, P_MODS
    LI r2, BACKUP
    LI r3, 16
    CALL copiar
    LD r2, r0, V_SLOT
    LI r1, 0
    ST r1, r2, P_EST
    ST r1, r2, P_NC
    JMP ap_fin

revertir:
    PUSH lr
    LI r1, BACKUP
    LD r2, r0, V_SLOT
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r3, 16
    CALL copiar
    LD r2, r0, V_SLOT
    LD r1, r0, V_OLD_EST
    ST r1, r2, P_EST
    LD r1, r0, V_OLD_NC
    ST r1, r2, P_NC
    LD r1, r0, V_DOS
    JZ r1, rv_f
    LI r1, BACKUP2
    LD r2, r0, V_SLOT2
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r3, 16
    CALL copiar
    LD r2, r0, V_SLOT2
    LD r1, r0, V_OLD_EST2
    ST r1, r2, P_EST
    LD r1, r0, V_OLD_NC2
    ST r1, r2, P_NC
rv_f:
    POP lr
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
evolucionar:                    ; un ciclo: proponer -> verificar -> evaluar -> conservar o revertir
    PUSH lr
    CALL proponer
    CALL aplicar
    JZ r1, evo_ok
    LD r2, r0, P_RECH
    ADDI r2, 1
    ST r2, r0, P_RECH
    JMP evo_fin
evo_ok:
    CALL evaluar
    ST r1, r0, V_NUEVO
    LD r2, r0, P_BEST           ; r2 = error del estado actual
    MOV r3, r1
    SLT r3, r2
    JNZ r3, evo_baja            ; mejor que el estado actual
    LD r3, r0, V_DOS
    JNZ r3, evo_rev             ; una propuesta doble solo se acepta si MEJORA (sin deriva neutral ni recocido)
    MOV r3, r2
    SLT r3, r1
    JZ r3, evo_fin              ; empate: se conserva (deriva neutral)
    SUB r1, r2                  ; peor: recocido -> se acepta con prob. 1/(1+d*d/HOT)
    MUL r1, r1
    DIVI r1, HOT
    ADDI r1, 1
    MOV r3, r1
    CALL rand_n
    JZ r1, evo_peor
evo_rev:
    CALL revertir
    JMP evo_fin
evo_peor:
    LD r1, r0, V_NUEVO
    ST r1, r0, P_BEST
    JMP evo_fin
evo_baja:
    JNZ r1, eb_vok              ; aún hay error de entrenamiento: nada que validar
    CALL validar_prueba         ; entrenamiento perfecto: ¿pasa también la PRUEBA?
    JZ r1, eb_pasa
    LD r2, r0, P_SOBRE          ; memorizó los ejemplos: se descarta el cambio
    ADDI r2, 1
    ST r2, r0, P_SOBRE
    CALL revertir
    JMP evo_fin
eb_pasa:
    LI r1, 0
eb_vok:
    ST r1, r0, P_BEST
    LD r2, r0, P_MIN
    MOV r3, r1
    SLT r3, r2
    JZ r3, evo_fin              ; mejora, pero no supera el récord
    ST r2, r0, V_OLDERR
    ST r1, r0, P_MIN
    CALL fijar_record
    LD r1, r0, P_MIN
    LD r2, r0, V_OLDERR
    MOV r3, r2
    SUB r3, r1                  ; cuánto mejoró
    MULI r3, 16
    MOV r4, r3
    SLT r4, r2
    JNZ r4, evo_fin             ; mejora menor al 6%: se conserva, pero no cuenta como avance
    LI r2, 0                    ; (ni reinicia el contador de estancamiento, ni premia al tipo de retoque)
    ST r2, r0, P_SINMEJ
    LD r2, r0, P_ACEPT
    ADDI r2, 1
    ST r2, r0, P_ACEPT
    LD r1, r0, V_KIND           ; el tipo de retoque que logró un récord gana peso
    LD r2, r1, P_PESOS
    ADDI r2, 3
    MOV r3, r2
    SLTI r3, PESO_MAX+1
    JNZ r3, eb_pm
    LI r2, PESO_MAX             ; ningún tipo de retoque pasa del tope
eb_pm:
    ST r2, r1, P_PESOS
    LD r2, r1, P_REC
    ADDI r2, 1
    ST r2, r1, P_REC
    LD r1, r0, V_KIND
    SEQI r1, 11
    JNZ r1, eb_pr
    LD r1, r0, V_KIND
    SEQI r1, 12
    JZ r1, eb_nl
eb_pr:
    CALL lib_premiar            ; la pieza de la biblioteca que se usó sube de puntaje
eb_nl:
    CALL normalizar_pesos
    CALL imprimir_mejora
    LD r1, r0, P_BEST
    JNZ r1, evo_fin
    CALL mision_cumplida
evo_fin:
    LD r1, r0, P_SINMEJ
    ADDI r1, 1
    ST r1, r0, P_SINMEJ
    MOV r2, r1
    MODI r2, RET_EVERY
    JNZ r2, evo_nr
    CALL volver_al_record
    LD r1, r0, P_SINMEJ
evo_nr:
    SLTI r1, LIM_ESTANCADO
    JNZ r1, evo_ret
    CALL perturbar
evo_ret:
    POP lr
    RET

perturbar:                      ; mucho tiempo sin mejorar: se vacía la cadena y se reconstruye de forma voraz
    PUSH lr
    LI r2, 0
    LI r3, NSLOT
pt_l:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, pt_l
    LI r1, str_pert
    CALL puts
    LI r1, GREEDY_REINICIO
    JZ r1, pt_nv
    CALL es_multi
    JZ r1, pt_nv
    CALL voraz_multi
pt_nv:
    CALL evaluar
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    CALL fijar_record
    LI r2, 0
    ST r2, r0, P_SINMEJ
    LD r1, r0, P_BEST           ; (fijar_record pisa r1: se vuelve a leer el error)
    JNZ r1, pt_f
    CALL validar_prueba
    JNZ r1, pt_so
    POP lr
    JMP mision_cumplida
pt_so:
    LI r1, 1
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
pt_f:
    POP lr
    RET

fijar_record:                   ; la cadena actual pasa a ser el mejor estado conocido
    PUSH lr
    LI r1, P_EST
    LI r2, BESTC
    LI r3, 160
    CALL copiar
    POP lr
    RET
volver_al_record:               ; el estado actual vuelve al mejor conocido
    PUSH lr
    LI r1, BESTC
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LD r1, r0, P_MIN
    ST r1, r0, P_BEST
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

; =====================================================================
;  CONSOLIDACIÓN Y BIBLIOTECA DE HABILIDADES
; =====================================================================
podar:                          ; prueba quitar cada módulo, DE ATRÁS HACIA ADELANTE (primero los que consumen, después
    PUSH lr                     ; los que producen) y repite hasta que no se pueda quitar nada más
pd_pasada:
    LI r1, 0
    ST r1, r0, V_PCH
    LI r1, NSLOT
    ST r1, r0, V_PI
pd_l:
    LD r1, r0, V_PI
    JZ r1, pd_fin
    ADDI r1, -1
    ST r1, r0, V_PI
    LD r3, r1, P_EST
    JZ r3, pd_l
    LI r4, 0
    ST r4, r1, P_EST
    CALL evaluar
    JNZ r1, pd_hace
    CALL validar_prueba
    JNZ r1, pd_hace
    LI r1, 1
    ST r1, r0, V_PCH            ; sigue cumpliendo entrenamiento Y prueba: queda quitado
    JMP pd_l
pd_hace:
    LD r2, r0, V_PI
    LI r4, 1
    ST r4, r2, P_EST            ; hacía falta: se restaura
    JMP pd_l
pd_fin:
    LD r1, r0, V_PCH
    JNZ r1, pd_pasada
    POP lr
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
biblioteca_guardar:             ; guarda en la biblioteca cada módulo de la cadena actual
    PUSH lr
    LI r1, 0
    ST r1, r0, V_PJ
bg_l:
    LD r1, r0, V_PJ
    SLTI r1, NSLOT
    JZ r1, bg_f
    LD r2, r0, V_PJ
    LD r3, r2, P_EST
    JZ r3, bg_n
    MOV r1, r2
    CALL lib_guardar_slot
bg_n:
    LD r1, r0, V_PJ
    ADDI r1, 1
    ST r1, r0, V_PJ
    JMP bg_l
bg_f:
    POP lr
    RET

lib_guardar_slot:               ; r1 = slot. Si la pieza ya estaba sube su puntaje; si no, la agrega
    PUSH lr                     ; (reemplazando una entrada vacía o la de menor puntaje)
    ST r1, r0, V_LS
    LD r2, r1, P_NC
    ST r2, r0, V_LNC
    SHLI r1, 4
    ADDI r1, P_MODS
    ST r1, r0, V_LPTR
    LI r3, 0
    ST r3, r0, V_LI
    ST r3, r0, V_LREP
    LI r3, 65535
    ST r3, r0, V_LMIN
lg_l:
    LD r1, r0, V_LI
    SLTI r1, LIB_N
    JZ r1, lg_ins
    LD r1, r0, V_LI
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    ST r1, r0, V_LE
    LD r2, r1, 1
    JZ r2, lg_vacia
    LD r3, r0, V_LNC
    SEQ r2, r3
    JZ r2, lg_pun
    LD r1, r0, V_LPTR
    LD r2, r0, V_LE
    ADDI r2, 2
    LD r3, r0, V_LNC
    CALL iguales
    JNZ r1, lg_dup
lg_pun:
    LD r1, r0, V_LE
    LD r2, r1, 0
    JMP lg_cand
lg_vacia:
    LI r2, 0
lg_cand:
    LD r3, r0, V_LMIN
    MOV r4, r2
    SLT r4, r3
    JZ r4, lg_sig
    ST r2, r0, V_LMIN
    LD r4, r0, V_LI
    ST r4, r0, V_LREP
lg_sig:
    LD r1, r0, V_LI
    ADDI r1, 1
    ST r1, r0, V_LI
    JMP lg_l
lg_dup:
    LD r1, r0, V_LE
    LD r2, r1, 0
    ADDI r2, 2
    MOV r3, r2
    SLTI r3, 251
    JNZ r3, lg_dok
    LI r2, 250
lg_dok:
    ST r2, r1, 0
    POP lr
    RET
lg_ins:
    LD r1, r0, V_LREP
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    ST r1, r0, V_LE
    LI r2, 2
    ST r2, r1, 0
    LD r2, r0, V_LNC
    ST r2, r1, 1
    LD r1, r0, V_LPTR
    LD r2, r0, V_LE
    ADDI r2, 2
    LI r3, 16
    CALL copiar
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

iguales:                        ; r1 = A, r2 = B, r3 = n  ->  r1 = 1 si las n palabras coinciden
    JZ r3, ig_si
ig_l:
    LD r4, r1, 0
    LD r5, r2, 0
    SUB r4, r5
    JNZ r4, ig_no
    ADDI r1, 1
    ADDI r2, 1
    ADDI r3, -1
    JNZ r3, ig_l
ig_si:
    LI r1, 1
    RET
ig_no:
    LI r1, 0
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
lib_elegir:                     ; ruleta según el puntaje -> r1 = índice, o LIB_N si la biblioteca está vacía
    PUSH lr
    LI r2, 0
    LI r3, 0
le_s:
    MOV r1, r3
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r4, r1, 1
    JZ r4, le_sn
    LD r4, r1, 0
    ADD r2, r4
le_sn:
    ADDI r3, 1
    MOV r4, r3
    SLTI r4, LIB_N
    JNZ r4, le_s
    JNZ r2, le_t
    LI r1, LIB_N
    POP lr
    RET
le_t:
    MOV r3, r2
    CALL rand_n
    LI r3, 0
le_f:
    MOV r5, r3
    MULI r5, LIB_ENT
    ADDI r5, P_LIB
    LD r4, r5, 1
    JZ r4, le_fn
    LD r4, r5, 0
    MOV r6, r1
    SLT r6, r4
    JNZ r6, le_ok
    SUB r1, r4
le_fn:
    ADDI r3, 1
    MOV r6, r3
    SLTI r6, LIB_N
    JNZ r6, le_f
    LI r3, 0                    ; (no debería ocurrir) por seguridad: la primera pieza
le_ok:
    MOV r1, r3
    POP lr
    RET

lib_proponer:                   ; la propuesta es una pieza de la biblioteca (en un slot libre o al azar)
    PUSH lr
    CALL lib_elegir
    MOV r2, r1
    SEQI r2, LIB_N
    JNZ r2, lpr_vacia
    ST r1, r0, V_LIDX
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r3, r1, 1
    ST r3, r0, PRO_N
    ADDI r1, 2
    LI r2, PRO_W
    LI r3, 16
    CALL copiar
    LI r3, 2
    CALL rand_n
    JZ r1, lpr_f
    CALL slot_libre
    ST r1, r0, V_SLOT
lpr_f:
    POP lr
    RET
lpr_vacia:                      ; biblioteca vacía: se comporta como "nuevo"
    LI r1, 0
    ST r1, r0, V_KIND
    CALL modulo_fresco
    POP lr
    RET

slot_final:                     ; -> r1 = índice siguiente al último slot activo (0 si la cadena está vacía)
    LI r1, NSLOT
sf_l:
    JZ r1, sf_f
    ADDI r1, -1
    LD r2, r1, P_EST
    JNZ r2, sf_h
    JMP sf_l
sf_h:
    ADDI r1, 1
sf_f:
    RET

lib_elegir_uniforme:            ; pieza al azar, todas con la misma probabilidad -> r1 = índice, o LIB_N si no hay
    PUSH lr
    LI r2, 0
    LI r3, 0
leu_c:
    MOV r1, r3
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r4, r1, 1
    JZ r4, leu_cn
    ADDI r2, 1
leu_cn:
    ADDI r3, 1
    MOV r4, r3
    SLTI r4, LIB_N
    JNZ r4, leu_c
    JNZ r2, leu_t
    LI r1, LIB_N
    POP lr
    RET
leu_t:
    MOV r3, r2
    CALL rand_n                 ; r1 = cuál de las piezas ocupadas (0..n-1)
    LI r3, 0
leu_f:
    MOV r5, r3
    MULI r5, LIB_ENT
    ADDI r5, P_LIB
    LD r4, r5, 1
    JZ r4, leu_fn
    JZ r1, leu_ok
    ADDI r1, -1
leu_fn:
    ADDI r3, 1
    MOV r6, r3
    SLTI r6, LIB_N
    JNZ r6, leu_f
    LI r3, 0                    ; (no debería ocurrir)
leu_ok:
    MOV r1, r3
    POP lr
    RET

lib_combinar:                   ; PROPUESTA DOBLE: (1) una pieza de la biblioteca que deja su resultado en un canal
    PUSH lr                     ; auxiliar cK, y (2) un módulo que lo combina con la salida:  c7 = c7 OP cK
    CALL lib_elegir_uniforme
    MOV r2, r1
    SEQI r2, LIB_N
    JNZ r2, lcb_vacia
    ST r1, r0, V_LIDX
    CALL slot_final             ; la pieza va después del último módulo activo...
    MOV r2, r1
    ADDI r2, 1
    SLTI r2, NSLOT
    JNZ r2, lcb_ok
    LI r3, 2                    ; ...y si ahí no caben dos, reemplaza el FINAL de la cadena
    CALL rand_n
    ADDI r1, NSLOT-3
lcb_ok:
    ST r1, r0, V_SLOT
    ADDI r1, 1
    ST r1, r0, V_SLOT2
    LI r1, 1
    ST r1, r0, V_DOS
    LD r1, r0, V_LIDX
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r3, r1, 1
    ST r3, r0, PRO_N
    ADDI r1, 2
    LI r2, PRO_W
    LI r3, 16
    CALL copiar
    LI r3, 6
    CALL rand_n
    ADDI r1, 1
    ST r1, r0, V_TMP            ; K = canal auxiliar 1..6
    LD r2, r0, PRO_N
    SEQI r2, 10
    JNZ r2, lcb_l
    LD r2, r0, PRO_N
    SEQI r2, 8
    JNZ r2, lcb_se
    LD r2, r0, PRO_N
    SEQI r2, 9
    JNZ r2, lcb_se              ; acumulador: palabra 6
    LD r2, r0, PRO_N
    SEQI r2, 12
    JNZ r2, lcb_bf              ; bucle filtrado: palabra 10
    LI r5, PRO_W+3              ; cadena: su ST es la palabra 3
    JMP lcb_s
lcb_se:
    LI r5, PRO_W+6              ; selector: palabra 6
    JMP lcb_s
lcb_bf:
    LI r5, PRO_W+10
    JMP lcb_s
lcb_l:
    LI r5, PRO_W+8              ; bucle: palabra 8
lcb_s:
    LD r2, r0, V_TMP
    ADDI r2, CH
    LD r1, r5, 0
    CALL w_setimm               ; la pieza ahora escribe en cK
    ST r1, r5, 0
    LI r1, 5
    ST r1, r0, PRO2_N
    LI r1, OP_LD                ; LD r1, c7
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO2_W
    LD r4, r0, V_TMP            ; LD r2, cK
    ADDI r4, CH
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL armar
    ST r1, r0, PRO2_W+1
    LI r3, 2                    ; operación: 50% ADD, 50% cualquiera
    CALL rand_n
    JZ r1, lcb_add
    CALL elegir_op
    JMP lcb_op
lcb_add:
    LI r1, OP_ADD
lcb_op:
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL armar                  ; <OP> r1, r2
    ST r1, r0, PRO2_W+2
    LI r1, OP_ST                ; ST r1, c7
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO2_W+3
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO2_W+4
    POP lr
    RET
lcb_vacia:                      ; sin biblioteca o sin lugar: se comporta como "nuevo"
    LD r2, r0, P_FB
    ADDI r2, 1
    ST r2, r0, P_FB
    LI r1, 0
    ST r1, r0, V_KIND
    CALL modulo_fresco
    POP lr
    RET

lib_premiar:                    ; la pieza usada logró un récord: +3 de puntaje (tope 250)
    LD r1, r0, V_LIDX
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r2, r1, 0
    ADDI r2, 3
    MOV r3, r2
    SLTI r3, 251
    JNZ r3, lpm_ok
    LI r2, 250
lpm_ok:
    ST r2, r1, 0
    RET

abandonar_mision:               ; se acabó el presupuesto de un acertijo: queda pendiente y se sigue con el siguiente
    PUSH lr
    LI r1, str_aband
    CALL puts
    LD r1, r0, P_MIS
    CALL putn
    CALL putnl
    LI r1, 0
    CALL gen_resultado
    LD r1, r0, P_MIS
    MOV r2, r1
    SLTI r2, NMIS
    JZ r2, ab_np                ; las inventadas no quedan como pendientes
    LI r2, 1
    SHL r2, r1
    LD r3, r0, P_PEND
    OR r3, r2
    ST r3, r0, P_PEND
ab_np:
    ADDI r1, 1
    ST r1, r0, P_MIS
    LI r2, 0
    ST r2, r0, P_CMIS
    SLTI r1, NTOT
    JZ r1, ab_f
    CALL preparar_gen
    CALL elegir_inicio
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    CALL fijar_record
    LI r2, 0
    ST r2, r0, P_SINMEJ
    LD r1, r0, P_BEST
    JNZ r1, ab_n
    CALL validar_prueba
    JNZ r1, ab_s
    CALL guardar_estado
    CALL corte_cadena
    JZ r1, ab_seg
    POP lr
    JMP sin_pasos
ab_seg:
    POP lr
    JMP mision_cumplida
ab_s:
    LI r1, 1
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
ab_n:
    CALL imprimir_mision
ab_f:
    POP lr
    RET

; =====================================================================
;  MISIONES PROPIAS: el sistema inventa tareas con solución garantizada
; =====================================================================
preparar_gen:                   ; si la misión que toca es una inventada, la inventa
    PUSH lr
    LD r1, r0, P_MIS
    SLTI r1, NMIS
    JNZ r1, pg_f
    LI r1, MODO
    JZ r1, pg_m
    CALL generar_int            ; modo interactivo: el sistema inventa un ENTORNO nuevo
    JMP pg_f
pg_m:
    CALL generar_mision
pg_f:
    POP lr
    RET

gen_resultado:                  ; r1 = 1 si la misión actual se resolvió, 0 si no. Solo para las inventadas: ajusta la dificultad
    LD r2, r0, P_MIS
    SLTI r2, NMIS
    JNZ r2, gr_f
    ST r1, r0, V_TMP
    LI r2, MODO
    JZ r2, gr_nc
    LD r3, r0, P_CELL
    MOV r2, r3
    SLTI r2, NCELL
    JZ r2, gr_nc
    LD r4, r3, CELLT
    MOV r5, r4
    ANDI r5, 255
    SHLI r5, 1
    OR r5, r1
    ANDI r5, 255
    SHRI r4, 8
    ANDI r4, 15
    ADDI r4, 1
    MOV r6, r4
    SLTI r6, 9
    JNZ r6, gr_n8
    LI r4, 8
gr_n8:
    SHLI r4, 8
    OR r4, r5
    LD r6, r3, CELLT           ; la frontera (bits 12..15) se conserva y solo sube con un acierto
    SHRI r6, 12
    ANDI r6, 15
    LD r2, r3, CELLK
    ANDI r2, 1
    JNZ r2, gr_fz              ; línea y puerta no tienen parámetro
    JZ r1, gr_fz
    LD r7, r0, MGEN+1
    LD r2, r3, CELLF
    ANDI r2, 64
    JZ r2, gr_fp
    SHRI r7, 4                  ; periódico: el parámetro es P
gr_fp:
    MOV r2, r6
    SLT r2, r7
    JZ r2, gr_fz
    MOV r6, r7
gr_fz:
    SHLI r6, 12
    OR r4, r6
    ST r4, r3, CELLT
gr_nc:
    LD r3, r0, P_NIVEL
    LI r4, MODO
    JZ r4, gr_k0
    LD r2, r0, MGEN+6           ; modo interactivo: las estadísticas son por TIPO REAL de entorno (no por el nivel alcanzado)
    ANDI r2, 6
    SHRI r2, 1
    MOV r4, r2
    ANDI r4, 1
    SHLI r4, 1
    SHRI r2, 1
    ADD r4, r2
    ADDI r4, 1                  ; tipo = 1 + 2*puerta + semáforo
    JMP gr_k1
gr_k0:
    MOV r4, r3
gr_k1:
    LD r2, r4, P_GTRY
    ADDI r2, 1
    ST r2, r4, P_GTRY
    LD r1, r0, V_TMP
    JZ r1, gr_no
    LD r2, r4, P_GOK
    ADDI r2, 1
    ST r2, r4, P_GOK
    LD r2, r0, P_RACHA
    ADDI r2, 1
    ST r2, r0, P_RACHA
    SLTI r2, 2
    JNZ r2, gr_f                ; hacen falta 2 aciertos seguidos para subir de nivel
    LI r2, 0
    ST r2, r0, P_RACHA
    MOV r2, r3
    LI r4, MODO
    ADDI r4, 3
    SLT r2, r4
    JZ r2, gr_f                 ; ya está en el nivel máximo (3 en modo normal, 4 en el interactivo)
    ADDI r3, 1
    ST r3, r0, P_NIVEL
    JMP gr_f
gr_no:
    LI r2, 0
    ST r2, r0, P_RACHA
    MOV r2, r3
    SLTI r2, 2
    JNZ r2, gr_f                ; ya está en el nivel mínimo
    ADDI r3, -1
    ST r3, r0, P_NIVEL
gr_f:
    RET

; =====================================================================
;  COMPOSICIÓN: una CAPA encima de una política ya aprendida
;  Base (slots 0..3): una cadena que ya resuelve algo (la heredada, o la última de PUERTA).
;  Capa (slots 4..7):  c3 = c4 SLT k ; c3 = c3 + c3 (opcional) ; c7 = c7 OP c3 ; c4 = c4 + 1
;  Es decir: "durante los primeros k turnos, quedarse quieto" encima de la política base, con el contador en
;  OTRO canal de memoria (c4), porque la base usa c6 y c5. Se prueban todas las capas posibles.
; =====================================================================
.if MODO
buscar_capa:                    ; -> r1 = 1 si una base + capa resuelve (y generaliza); queda instalada. Si no, r1 = 0 y la cadena heredada (SAVEC) vuelve a P_EST
    PUSH lr
    LI r1, 1
    ST r1, r0, V_FAST
    CALL buscar_capa2
    LI r2, 0
    ST r2, r0, V_FAST
    POP lr
    RET
inst_cmod:                      ; r1 = índice 0..27 -> (K, K2); instala en el slot 4 el módulo de 6 palabras y lo verifica -> r1 = 1 si quedó
    PUSH lr
    LI r2, 2
    MOV r3, r1
icm_d:
    MOV r4, r2
    ADDI r4, -1
    MOV r5, r3
    SLT r5, r4
    JNZ r5, icm_f
    SUB r3, r4
    ADDI r2, 1
    JMP icm_d
icm_f:
    ST r2, r0, V_FB             ; K
    ADDI r3, 1
    ST r3, r0, V_FC             ; K2
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LD r4, r0, VM_CH
    CALL armar
    ST r1, r0, PRO_W
    LI r1, OP_MODI
    LI r2, 1
    LI r3, 0
    LD r4, r0, V_FB
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, OP_SLTI
    LI r2, 1
    LI r3, 0
    LD r4, r0, V_FC
    CALL armar
    ST r1, r0, PRO_W+2
    LI r1, OP_SHLI
    LI r2, 1
    LI r3, 0
    LI r4, 1
    CALL armar
    ST r1, r0, PRO_W+3
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LI r4, CH+3
    CALL armar
    ST r1, r0, PRO_W+4
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL armar
    ST r1, r0, PRO_W+5
    LI r1, PRO_W
    LI r2, 6
    CALL verificar
    JNZ r1, icm_no
    LI r1, PRO_W
    LI r2, P_MODS+64
    LI r3, 6
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+4
    LI r1, 6
    ST r1, r0, P_NC+4
    POP lr
    RET
icm_no:
    LI r1, 0
    POP lr
    RET

buscar_capa2:
    PUSH lr
    LD r1, r0, VM_L
    JNZ r1, bq_t
    CALL mem_tablas2
    LI r1, 1
    ST r1, r0, VM_L
bq_t:
    LI r1, 0
    ST r1, r0, VM_Q
bq_b:
    LD r1, r0, VM_Q             ; base 0 = la cadena heredada, bases 1..8 = la caché ciega
    JNZ r1, bq_b1
    LI r1, SAVEC
    JMP bq_cp
bq_b1:
    ADDI r1, -1                 ; bases 1..CACHE_N = entradas de la caché ciega
    CALL cache_dir
    CALL cache_exp
    JMP bq_cx
bq_cp:
    LI r2, P_EST
    LI r3, 160
    CALL copiar
bq_cx:
    LD r1, r0, P_EST
    JZ r1, bq_nb                ; base vacía
    LI r3, 4                    ; los slots 4..7 deben estar libres
bq_f:
    LD r1, r3, P_EST
    JNZ r1, bq_nb
    ADDI r3, 1
    MOV r1, r3
    SLTI r1, NSLOT
    JNZ r1, bq_f
    CALL base_mision            ; periódico + solo distancia: las capas de siempre no pueden resolverlo; va directo a la composición
    LD r1, r1, 6
    ANDI r1, 96
    SEQI r1, 96
    JNZ r1, bq_cm
    CALL base_mision            ; puerta + solo distancia (sin semáforo ni periódico)
    LD r1, r1, 6
    ANDI r1, 98
    SEQI r1, 34
    JNZ r1, bq_cb
    LI r1, 0
    ST r1, r0, VM_I
bq_i:
    LD r1, r0, VM_I
    SHLI r1, 3
    ADDI r1, M2_T5
    LI r2, 4
    CALL inst_mod
    JZ r1, bq_in
    LI r1, 0
    ST r1, r0, VM_J             ; 0 = sin duplicar, 1 = con duplicar
bq_j:
    LD r1, r0, VM_J
    JNZ r1, bq_jm
    LI r1, 0
    ST r1, r0, P_EST+5
    JMP bq_jk
bq_jm:
    LI r1, M2_T6
    LI r2, 5
    CALL inst_mod
    JZ r1, bq_jn
bq_jk:
    LI r1, 0
    ST r1, r0, VM_K
bq_k:
    LD r1, r0, VM_K
    SHLI r1, 3
    ADDI r1, M2_T7
    LI r2, 6
    CALL inst_mod
    JZ r1, bq_kn
    LI r1, M2_T8
    LI r2, 7
    CALL inst_mod
    JZ r1, bq_kn
    CALL evaluar
    JNZ r1, bq_kn
    CALL validar_prueba
    JNZ r1, bq_kn
    LD r2, r0, P_PARES
    ADDI r2, 1
    ST r2, r0, P_PARES
    LI r1, 1
    POP lr
    RET
bq_kn:
    LD r1, r0, VM_K
    ADDI r1, 1
    ST r1, r0, VM_K
    SLTI r1, 2
    JNZ r1, bq_k
bq_jn:
    LD r1, r0, VM_J
    ADDI r1, 1
    ST r1, r0, VM_J
    SLTI r1, 2
    JNZ r1, bq_j
bq_in:
    LD r1, r0, VM_I
    ADDI r1, 1
    ST r1, r0, VM_I
    SLTI r1, 8
    JNZ r1, bq_i
    LI r1, NCAPA_MOD            ; capas periódicas:  c3 = 2*((c4 mod K) < K2) ; c7 |= c3 ; c4++
    JZ r1, bq_cm
    LI r1, 0
    ST r1, r0, VM_I
bq_mi:
    LI r1, 0
    ST r1, r0, P_EST+5
    LI r1, CH+4
    ST r1, r0, VM_CH
    LD r1, r0, VM_I
    CALL inst_cmod
    JZ r1, bq_mn
    LI r1, M2_T7
    LI r2, 6
    CALL inst_mod
    JZ r1, bq_mn
    LI r1, M2_T8
    LI r2, 7
    CALL inst_mod
    JZ r1, bq_mn
    CALL evaluar
    JNZ r1, bq_mn
    CALL validar_prueba
    JNZ r1, bq_mn
    LD r2, r0, P_PARES
    ADDI r2, 1
    ST r2, r0, P_PARES
    LI r1, 1
    POP lr
    RET
bq_mn:
    LD r1, r0, VM_I
    ADDI r1, 1
    ST r1, r0, VM_I
    SLTI r1, NCAPA_MOD
    JNZ r1, bq_mi
; ---- COMPOSICIÓN: periódico + solo distancia. La base (gradiente) actualiza su memoria sin mirar el rojo; se la ATRASA al slot 7
;      y se la condiciona a que el agente se haya movido (c7 < 2), y la fase del reloj (c2 mod K) < K2 pone c7 = 2 en rojo.
bq_cm:
    CALL base_mision
    LD r1, r1, 6
    ANDI r1, 96
    SEQI r1, 96
    JZ r1, bq_nb
    LI r5, 0                    ; SUSTITUCIÓN DE SENSOR: la base aprendió sin reloj y usa c2 como constante 0; aquí c2 es el reloj -> lee c5 (siempre 0)
bq_pq:
    LD r1, r5, P_EST
    JZ r1, bq_pn
    LD r6, r5, P_NC
    MOV r7, r5
    SHLI r7, 4
    ADDI r7, P_MODS
bq_pw:
    JZ r6, bq_pn
    LD r2, r7, 0
    MOV r3, r2
    SHRI r3, 24
    SEQI r3, OP_LD
    JZ r3, bq_ps
    MOV r3, r2
    ANDI r3, 65535
    SEQI r3, CH+2
    JZ r3, bq_ps
    ADDI r2, 3
    ST r2, r7, 0
bq_ps:
    ADDI r7, 1
    ADDI r6, -1
    JMP bq_pw
bq_pn:
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 4
    JNZ r1, bq_pq
    LI r5, 0                    ; los módulos parcheados vuelven a pasar por el verificador
bq_pv:
    LD r1, r5, P_EST
    JZ r1, bq_pvn
    ST r5, r0, VM_O
    MOV r1, r5
    SHLI r1, 4
    ADDI r1, P_MODS
    LD r2, r5, P_NC
    CALL verificar
    JNZ r1, bq_nb
    LD r5, r0, VM_O
bq_pvn:
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 4
    JNZ r1, bq_pv
    LI r1, 1
    ST r1, r0, VM_J            ; slot de la base que se difiere (1..3)
bq_cs:
    LD r2, r0, VM_J
    LD r1, r2, P_EST
    JZ r1, bq_csn
    LD r1, r2, P_NC
    ST r1, r0, VM_K
    ADDI r1, 3
    SLTI r1, 17
    JZ r1, bq_csn              ; con la guarda ya no cabe en un sector
    LI r1, 0
    ST r1, r0, VM_I
bq_cc:
    LD r2, r0, VM_J
    LI r1, 0
    ST r1, r2, P_EST           ; el slot j queda libre mientras dura la prueba
    ST r1, r0, P_EST+5
    LI r1, CH+2
    ST r1, r0, VM_CH
    LD r1, r0, VM_I
    CALL inst_cmod
    JZ r1, bq_ccn
    LI r1, M2_T7
    LI r2, 6
    CALL inst_mod
    JZ r1, bq_ccn
    LI r1, OP_LD               ; guarda:  LD c7 ; SLTI 2 ; JZ -> RET
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W
    LI r1, OP_SLTI
    LI r2, 1
    LI r3, 0
    LI r4, 2
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, OP_JZ
    LI r2, 1
    LI r3, 0
    LD r4, r0, VM_K
    ADDI r4, -1
    CALL armar
    ST r1, r0, PRO_W+2
    LD r1, r0, VM_J
    SHLI r1, 4
    ADDI r1, P_MODS            ; cuerpo del actualizador original (queda intacto en su slot)
    LI r2, PRO_W+3
    LD r3, r0, VM_K
    CALL copiar
    LI r1, PRO_W
    LD r2, r0, VM_K
    ADDI r2, 3
    CALL verificar
    JNZ r1, bq_ccn
    LI r1, PRO_W
    LI r2, P_MODS+112
    LD r3, r0, VM_K
    ADDI r3, 3
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+7
    LD r1, r0, VM_K
    ADDI r1, 3
    ST r1, r0, P_NC+7
    CALL evaluar
    JNZ r1, bq_ccn
    CALL validar_prueba
    JNZ r1, bq_ccn
    LD r2, r0, P_PARES
    ADDI r2, 1
    ST r2, r0, P_PARES
    LI r1, 1
    POP lr
    RET
bq_ccn:
    LI r1, 0
    ST r1, r0, P_EST+4
    ST r1, r0, P_NC+4
    ST r1, r0, P_EST+6
    ST r1, r0, P_NC+6
    ST r1, r0, P_EST+7
    ST r1, r0, P_NC+7
    LD r2, r0, VM_J
    LI r1, 1
    ST r1, r2, P_EST           ; se devuelve el slot j a la base
    LD r1, r0, VM_K
    ST r1, r2, P_NC
    LD r1, r0, VM_I
    ADDI r1, 1
    ST r1, r0, VM_I
    SLTI r1, NCAPA_MOD
    JNZ r1, bq_cc
bq_csn:
    LD r1, r0, VM_J
    ADDI r1, 1
    ST r1, r0, VM_J
    SLTI r1, 4
    JNZ r1, bq_cs
bq_nb:
    LD r1, r0, VM_Q
    ADDI r1, 1
    ST r1, r0, VM_Q
    SLTI r1, CACHE_N+1
    JNZ r1, bq_b
    LI r1, SAVEC                ; ninguna base sirvió: se restaura la cadena heredada
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LI r1, 0
    POP lr
    RET

; =====================================================================
;  CACHÉ CIEGA de cadenas resueltas (LRU de 8 entradas; no sabe de qué tipo de misión salió cada una)
; =====================================================================
; ---- COMPOSICIÓN: puerta + solo distancia. Cadena nueva:  slot 0  c5 = c6 ? c2 : c0  (distancia al botón antes de abrir, a la meta después)
;      slot 1  gradiente de la base (leyendo c5 y la memoria c4, el "cero" en c3)   slot 2  pulsar si !c6 && !c0
;      slot 3  actualizador de la base sobre c4, solo si hubo movimiento (c7 < 2)    slot 4  c6 |= (c0 == 0)
bq_cb:
    LI r1, P_MODS
    LI r2, BS_MODS
    LI r3, 64
    CALL copiar
    LI r5, 0
bq_cb1:
    LD r1, r5, P_EST
    ST r1, r5, BS_EST
    LD r1, r5, P_NC
    ST r1, r5, BS_NC
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 4
    JNZ r1, bq_cb1
    LD r1, r0, BS_EST
    JZ r1, bq_cbe
    LI r1, 1
    ST r1, r0, VM_J
bq_cbj:
    LD r2, r0, VM_J
    LD r1, r2, BS_EST
    JZ r1, bq_cbn
    LD r1, r2, BS_NC
    ST r1, r0, VM_K
    ADDI r1, 3
    SLTI r1, 17
    JZ r1, bq_cbn
    LI r5, 0
bq_cbc:
    LI r1, 0
    ST r1, r5, P_EST
    ST r1, r5, P_NC
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 8
    JNZ r1, bq_cbc
    LI r1, tpl_sel              ; slot 0
    LI r2, P_MODS
    LI r3, 7
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST
    LI r1, 7
    ST r1, r0, P_NC
    LI r1, BS_MODS              ; slot 1: gradiente de la base
    LI r2, P_MODS+16
    LD r3, r0, BS_NC
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+1
    LD r1, r0, BS_NC
    ST r1, r0, P_NC+1
    LI r1, tpl_pul              ; slot 2
    LI r2, P_MODS+32
    LI r3, 7
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+2
    LI r1, 7
    ST r1, r0, P_NC+2
    LI r1, OP_LD                ; slot 3: guarda + actualizador de la base
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL armar
    ST r1, r0, PRO_W
    LI r1, OP_SLTI
    LI r2, 1
    LI r3, 0
    LI r4, 2
    CALL armar
    ST r1, r0, PRO_W+1
    LI r1, OP_JZ
    LI r2, 1
    LI r3, 0
    LD r4, r0, VM_K
    ADDI r4, -1
    CALL armar
    ST r1, r0, PRO_W+2
    LD r1, r0, VM_J
    SHLI r1, 4
    ADDI r1, BS_MODS
    LI r2, PRO_W+3
    LD r3, r0, VM_K
    CALL copiar
    LI r1, PRO_W
    LI r2, P_MODS+48
    LD r3, r0, VM_K
    ADDI r3, 3
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+3
    LD r1, r0, VM_K
    ADDI r1, 3
    ST r1, r0, P_NC+3
    LI r1, tpl_flg              ; slot 4
    LI r2, P_MODS+64
    LI r3, 6
    CALL copiar
    LI r1, 1
    ST r1, r0, P_EST+4
    LI r1, 6
    ST r1, r0, P_NC+4
    LI r1, P_MODS+16            ; sustitución de sensores en lo copiado de la base: c0 -> c5, c6 -> c4, c2 -> c3
    LD r2, r0, P_NC+1
    CALL patch_b
    LI r1, P_MODS+48
    LD r2, r0, P_NC+3
    CALL patch_b
    LI r5, 0
bq_cbv:
    MOV r1, r5
    SHLI r1, 4
    ADDI r1, P_MODS
    LD r2, r5, P_NC
    ST r5, r0, VM_O
    CALL verificar
    JNZ r1, bq_cbx
    LD r5, r0, VM_O
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 5
    JNZ r1, bq_cbv
    CALL evaluar
    JNZ r1, bq_cbx
    CALL validar_prueba
    JNZ r1, bq_cbx
    LD r2, r0, P_PARES
    ADDI r2, 1
    ST r2, r0, P_PARES
    LI r1, 1
    POP lr
    RET
bq_cbx:
    LD r1, r0, VM_J
    ADDI r1, 1
    ST r1, r0, VM_J
    SLTI r1, 4
    JNZ r1, bq_cbj
bq_cbn:
    LI r1, BS_MODS              ; se devuelve la base tal como estaba
    LI r2, P_MODS
    LI r3, 64
    CALL copiar
    LI r5, 0
bq_cbr:
    LD r1, r5, BS_EST
    ST r1, r5, P_EST
    LD r1, r5, BS_NC
    ST r1, r5, P_NC
    LI r1, 0
    ADDI r5, 4
    ST r1, r5, P_EST
    ST r1, r5, P_NC
    ADDI r5, -3
    MOV r1, r5
    SLTI r1, 4
    JNZ r1, bq_cbr
bq_cbe:
    JMP bq_nb

patch_b:                        ; r1 = dirección, r2 = palabras: c0 -> c5, c6 -> c4, c2 -> c3 en los LD / ST
pb2_l:
    JZ r2, pb2_f
    LD r3, r1, 0
    MOV r4, r3
    SHRI r4, 24
    MOV r5, r4
    SEQI r5, OP_LD
    SEQI r4, OP_ST
    OR r5, r4
    JZ r5, pb2_n
    MOV r4, r3
    ANDI r4, 65535
    MOV r5, r4
    SEQI r5, CH+0
    JZ r5, pb2_a
    ADDI r3, 5
    JMP pb2_w
pb2_a:
    MOV r5, r4
    SEQI r5, CH+6
    JZ r5, pb2_b
    ADDI r3, -2
    JMP pb2_w
pb2_b:
    SEQI r4, CH+2
    JZ r4, pb2_n
    ADDI r3, 1
pb2_w:
    ST r3, r1, 0
pb2_n:
    ADDI r1, 1
    ADDI r2, -1
    JMP pb2_l
pb2_f:
    RET

tpl_sel:                        ; plantillas (nunca se ejecutan en el lugar: se copian a los slots)
    LD r1, r0, CH+6
    JZ r1, ts_a
    LD r1, r0, CH+2
    JMP ts_b
ts_a:
    LD r1, r0, CH+0
ts_b:
    ST r1, r0, CH+5
    RET
tpl_pul:
    LD r1, r0, CH+6
    JNZ r1, tp_f
    LD r1, r0, CH+0
    JNZ r1, tp_f
    LI r1, 2
    ST r1, r0, CH+7
tp_f:
    RET
tpl_flg:
    LD r1, r0, CH+0
    SEQI r1, 0
    LD r2, r0, CH+6
    OR r1, r2
    ST r1, r0, CH+6
    RET

ccmp:                           ; r1, r2 = direcciones, r3 = cantidad -> r1 = 1 si son iguales
    JZ r3, kcc_y
kcc_l:
    LD r4, r1, 0
    LD r5, r2, 0
    SUB r4, r5
    JNZ r4, kcc_n
    ADDI r1, 1
    ADDI r2, 1
    ADDI r3, -1
    JNZ r3, kcc_l
kcc_y:
    LI r1, 1
    RET
kcc_n:
    LI r1, 0
    RET

cache_exp:                      ; r1 = entrada -> deja la cadena (slots 0..3) en P_EST/P_NC/P_MODS y libres los slots 4..7
    PUSH lr
    ST r1, r0, VC_A
    LI r2, P_EST
    LI r3, 4
    CALL copiar
    LD r1, r0, VC_A
    ADDI r1, 4
    LI r2, P_NC
    LI r3, 4
    CALL copiar
    LI r5, 0
    LI r2, 4
kx_z:
    ST r5, r2, P_EST
    ST r5, r2, P_NC
    ADDI r2, 1
    MOV r6, r2
    SLTI r6, 8
    JNZ r6, kx_z
    ST r5, r0, VC_S
    ST r5, r0, VC_J             ; desplazamiento dentro del código compacto
kx_m:
    LD r5, r0, VC_S
    LD r6, r5, P_EST
    JZ r6, kx_s                 ; slot libre
    LD r3, r5, P_NC
    ST r3, r0, VC_T2
    LD r1, r0, VC_A
    ADDI r1, 8
    LD r2, r0, VC_J
    ADD r1, r2
    MOV r2, r5
    SHLI r2, 4
    ADDI r2, P_MODS
    CALL copiar
    LD r2, r0, VC_J
    LD r3, r0, VC_T2
    ADD r2, r3
    ST r2, r0, VC_J
kx_s:
    LD r5, r0, VC_S
    ADDI r5, 1
    ST r5, r0, VC_S
    SLTI r5, 4
    JNZ r5, kx_m
    POP lr
    RET

cache_pack_tmp:                 ; empaqueta los slots 0..3 de la cadena actual en CTMP2 -> r1 = 1 si cupo (<= 24 palabras de código)
    PUSH lr
    LI r2, 0
    LI r4, CACHE_W
kp_z:
    ST r2, r4, CTMP2-1
    ADDI r4, -1
    JNZ r4, kp_z
    LI r1, P_EST
    LI r2, CTMP2
    LI r3, 4
    CALL copiar
    LI r1, P_NC
    LI r2, CTMP2+4
    LI r3, 4
    CALL copiar
    LI r5, 0
    ST r5, r0, VC_S
    ST r5, r0, VC_J
kp_m:
    LD r5, r0, VC_S
    LD r6, r5, P_EST
    JZ r6, kp_s
    LD r3, r5, P_NC
    ST r3, r0, VC_T2
    LD r2, r0, VC_J
    ADD r2, r3
    SLTI r2, 25
    JZ r2, kp_big
    MOV r1, r5
    SHLI r1, 4
    ADDI r1, P_MODS
    LD r2, r0, VC_J
    ADDI r2, CTMP2+8
    LD r3, r0, VC_T2
    CALL copiar
    LD r2, r0, VC_J
    LD r3, r0, VC_T2
    ADD r2, r3
    ST r2, r0, VC_J
kp_s:
    LD r5, r0, VC_S
    ADDI r5, 1
    ST r5, r0, VC_S
    SLTI r5, 4
    JNZ r5, kp_m
    LI r1, 1
    POP lr
    RET
kp_big:
    LI r1, 0
    POP lr
    RET

cache_dir:                      ; r1 = índice de entrada -> r1 = dirección (dos bancos: PERS+800.. y PERS+636..)
    MOV r5, r1
    SLTI r5, 7
    JZ r5, cd_b
    MULI r1, CACHE_W
    ADDI r1, CACHE
    RET
cd_b:
    ADDI r1, -7
    MULI r1, CACHE_W
    ADDI r1, CACHE2
    RET

cache_frente:                   ; r1 = índice -> la entrada pasa al frente (las anteriores bajan un lugar)
    PUSH lr
    ST r1, r0, VC_I
    CALL cache_dir
    LI r2, CTMP
    LI r3, CACHE_W
    CALL copiar
kf_l:
    LD r1, r0, VC_I
    JZ r1, kf_e
    ADDI r1, -1
    CALL cache_dir
    ST r1, r0, VC_T2
    LD r1, r0, VC_I
    CALL cache_dir
    MOV r2, r1
    LD r1, r0, VC_T2
    LI r3, CACHE_W
    CALL copiar
    LD r1, r0, VC_I
    ADDI r1, -1
    ST r1, r0, VC_I
    JMP kf_l
kf_e:
    LI r1, CTMP
    LI r2, CACHE
    LI r3, CACHE_W
    CALL copiar
    POP lr
    RET

cache_guardar:                  ; guarda la cadena actual (slots 0..3) en la caché: si ya está, pasa al frente; si no, desaloja la más vieja
    PUSH lr
    LD r1, r0, P_EST
    JZ r1, kg_f
    CALL cache_pack_tmp
    JZ r1, kg_f
    LI r5, 0
    ST r5, r0, VC_T3
kg_l:
    LD r5, r0, VC_T3
    MOV r1, r5
    CALL cache_dir
    MOV r2, r1
    LI r1, CTMP2
    LI r3, CACHE_W
    CALL ccmp
    JNZ r1, kg_h
    LD r5, r0, VC_T3
    ADDI r5, 1
    ST r5, r0, VC_T3
    SLTI r5, CACHE_N
    JNZ r5, kg_l
    LI r1, CACHE_N-1            ; no estaba: se desaloja la última y se escribe la nueva al frente
    CALL cache_frente
    LI r1, CTMP2
    LI r2, CACHE
    LI r3, CACHE_W
    CALL copiar
    JMP kg_f
kg_h:
    LD r1, r0, VC_T3
    CALL cache_frente
kg_f:
    POP lr
    RET

; =====================================================================
;  GENERADOR DE ENTORNOS INTERACTIVOS (el sistema inventa sus misiones)
;  Nivel 1: línea (con o sin reloj).  Nivel 2: semáforo con espera 1..8.  Nivel 3: puerta con botón.
;  Todas llevan la bandera 8: el tope de turnos es el mínimo de cada episodio (ver cap_ep).
;  Puerta: s y botón del MISMO lado de la puerta, meta del lado opuesto (si no, el botón sobra).
; =====================================================================
peor_tipo:                      ; -> r1 = tipo (1..P_NIVEL) con más fallos acumulados, 0 si no hay fallos
    LI r1, 0
    ST r1, r0, VC_W
    ST r1, r0, VC_S             ; mejor cantidad de fallos
    LI r1, 1
    ST r1, r0, VC_I
kq_l:
    LD r2, r0, VC_I
    LD r3, r2, P_GTRY
    LD r4, r2, P_GOK
    SUB r3, r4                  ; fallos del tipo
    LD r4, r0, VC_S
    SLT r4, r3
    JZ r4, kq_n
    ST r3, r0, VC_S
    ST r2, r0, VC_W
kq_n:
    ADDI r2, 1
    ST r2, r0, VC_I
    LD r3, r0, P_NIVEL
    ADDI r3, 1
    SLT r2, r3
    JNZ r2, kq_l
    LD r1, r0, VC_W
    RET

generar_int:
    PUSH lr
    LD r1, r0, P_NIVEL
    JNZ r1, gx_n
    LI r1, 1
    ST r1, r0, P_NIVEL
gx_n:
    LD r3, r0, P_NIVEL          ; el tipo de entorno se sortea entre TODOS los niveles ya alcanzados (no solo el máximo)
    CALL rand_n
    ADDI r1, 1
    LI r2, FORZAR_TIPO          ; (solo para pruebas) distinto de 0: todas las misiones inventadas son de ese tipo
    JZ r2, gx_nf
    MOV r1, r2
gx_nf:
    ST r1, r0, V_TMP
    LI r2, FORZAR_TIPO
    JNZ r2, gx_dp
    LI r2, MODO
    JZ r2, gx_dp
    CALL elegir_celda           ; diagnóstico: la celda decide el tipo (r1 = tipo 1..4)
    ST r1, r0, V_TMP
    JMP gx_dq
gx_dp:
    LI r1, 255
    ST r1, r0, P_CELL           ; (tipo forzado o modo no interactivo: sin celda)
gx_dq:
    LD r1, r0, V_TMP
    SLTI r1, 2
    JNZ r1, gx_l1
    LD r1, r0, V_TMP
    SLTI r1, 3
    JNZ r1, gx_l2
    LD r1, r0, V_TMP
    SLTI r1, 4
    JZ r1, gx_l4
    LI r3, 4                    ; nivel 3: puerta, L impar 9..15
    CALL rand_n
    SHLI r1, 1
    ADDI r1, 9
    ST r1, r0, MGEN+4
    LI r1, 10
    ST r1, r0, MGEN+6
    LI r1, 5
    ST r1, r0, MGEN+1
    LI r1, gn_3
    JMP gx_h
gx_l4:
    LI r3, 4                    ; nivel 4: semáforo + puerta (esperar N turnos y recién después pulsar el botón y cruzar)
    CALL rand_n
    SHLI r1, 1
    ADDI r1, 9
    ST r1, r0, MGEN+4
    LI r1, 14
    ST r1, r0, MGEN+6
    LI r3, 8
    CALL rand_n
    ADDI r1, 1
    ST r1, r0, MGEN+1
    LI r1, gn_4
    JMP gx_h
gx_l1:
    LI r3, 9                    ; nivel 1: línea de 8..16 celdas
    CALL rand_n
    ADDI r1, 8
    ST r1, r0, MGEN+4
    LI r3, 2
    CALL rand_n                 ; 0 con reloj, 1 sin reloj
    ORI r1, 8
    ST r1, r0, MGEN+6
    LI r1, 5
    ST r1, r0, MGEN+1
    LI r1, gn_1
    JMP gx_h
gx_l2:
    LI r3, 9                    ; nivel 2: semáforo
    CALL rand_n
    ADDI r1, 8
    ST r1, r0, MGEN+4
    LI r1, 13
    ST r1, r0, MGEN+6
    LI r3, 8
    CALL rand_n
    ADDI r1, 1
    ST r1, r0, MGEN+1           ; turnos de espera 1..8
    LI r1, gn_2
gx_h:
    ST r1, r0, MGEN
    LD r3, r0, P_CELL           ; la celda fija la espera N y las banderas (sin reloj / sin pista)
    MOV r2, r3
    SLTI r2, NCELL
    JZ r2, gx_hn
    LD r2, r3, CELLK
    SEQI r2, 1
    JZ r2, gx_h1
    LD r2, r3, CELLF
    ORI r2, 8
    ST r2, r0, MGEN+6
    JMP gx_hn
gx_h1:
    LD r2, r3, CELLK
    SEQI r2, 3
    JNZ r2, gx_h2
    CALL muestrear_param
    ST r1, r0, MGEN+1
    LD r3, r0, P_CELL
gx_h2:
    LD r2, r0, MGEN+6
    LD r4, r3, CELLF
    OR r2, r4
    MOV r5, r4
    ANDI r5, 128
    JZ r5, gx_hs
    ANDI r2, 0xFF7E             ; periódico con reloj: sin la bandera "sin reloj" y sin el marcador 128
gx_hs:
    ST r2, r0, MGEN+6
gx_hn:
    LI r1, 8
    ST r1, r0, MGEN+2
    LI r1, 12
    ST r1, r0, MGEN+3
    LD r1, r0, MGEN+4
    SHLI r1, 1
    ADDI r1, 12
    ST r1, r0, MGEN+5           ; tope global amplio (el que manda es el de cada episodio)
    LI r1, 0
    ST r1, r0, VM_I
gx_e:
    LD r1, r0, MGEN+6
    ANDI r1, 2
    JNZ r1, gx_p
    LD r3, r0, MGEN+4           ; línea / semáforo: (s, g) al azar con s != g
    CALL rand_n
    ST r1, r0, VM_K
    LD r3, r0, MGEN+4
    CALL rand_n
    ST r1, r0, VM_O
    LD r1, r0, VM_I
    JNZ r1, gx_e1
    LI r1, 0                    ; el primer episodio arranca en la pared izquierda
    ST r1, r0, VM_K
    JMP gx_ed
gx_e1:
    LD r1, r0, VM_I
    SEQI r1, 1
    JZ r1, gx_ed
    LD r1, r0, MGEN+4           ; el segundo, en la pared derecha
    ADDI r1, -1
    ST r1, r0, VM_K
gx_ed:
    LD r1, r0, VM_K
    LD r2, r0, VM_O
    SEQ r1, r2
    JZ r1, gx_w
    LD r3, r0, MGEN+4
    ADDI r3, -1
    CALL rand_n
    ADDI r1, 1
    LD r2, r0, VM_O
    ADD r1, r2
    LD r2, r0, MGEN+4
    MOD r1, r2
    ST r1, r0, VM_O
gx_w:
    LD r1, r0, VM_I
    SHLI r1, 1
    ADDI r1, MGEN+7
    LD r2, r0, VM_K
    ST r2, r1, 0
    LD r2, r0, VM_O
    ST r2, r1, 1
    JMP gx_nx
gx_p:
    LD r1, r0, MGEN+4           ; puerta en la casilla D = L/2
    SHRI r1, 1
    ST r1, r0, VM_N
    LI r3, 2
    CALL rand_n
    ST r1, r0, VM_J             ; lado del botón: 0 izquierda, 1 derecha
    LD r3, r0, VM_N
    CALL rand_n
    ST r1, r0, VM_K             ; s (relativo)
    LD r3, r0, VM_N
    CALL rand_n
    ST r1, r0, VM_D             ; botón (relativo)
    LD r3, r0, VM_N
    CALL rand_n
    ST r1, r0, VM_O             ; meta (relativa)
    LD r1, r0, VM_N
    ADDI r1, 1
    ST r1, r0, V_TMP3           ; desplazamiento del lado derecho = D + 1
    LD r1, r0, VM_J
    JNZ r1, gx_p1
    LD r1, r0, V_TMP3           ; botón a la izquierda: s y botón en 0..D-1, meta en D+1..
    LD r2, r0, VM_O
    ADD r1, r2
    ST r1, r0, VM_O
    JMP gx_pw
gx_p1:
    LD r1, r0, V_TMP3           ; botón a la derecha: s y botón en D+1.., meta en 0..D-1
    LD r2, r0, VM_K
    ADD r2, r1
    ST r2, r0, VM_K
    LD r2, r0, VM_D
    ADD r2, r1
    ST r2, r0, VM_D
gx_pw:
    LD r1, r0, VM_D
    SHLI r1, 4
    LD r2, r0, VM_O
    ADD r1, r2                  ; meta + 16 * botón
    LD r3, r0, VM_I
    SHLI r3, 1
    ADDI r3, MGEN+7
    LD r2, r0, VM_K
    ST r2, r3, 0
    ST r1, r3, 1
gx_nx:
    LD r1, r0, VM_I
    ADDI r1, 1
    ST r1, r0, VM_I
    SLTI r1, 20
    JNZ r1, gx_e
    POP lr
    RET

.endif
generar_mision:                 ; inventa una misión: una RECETA oculta de d módulos (d = nivel) sobre entradas al azar.
    PUSH lr                     ; Las salidas de la receta son los ejemplos: la misión SIEMPRE tiene solución.
    LI r1, P_EST
    LI r2, SAVEC
    LI r3, 160
    CALL copiar                 ; se guarda la cadena actual del sistema
    LI r1, 0
    ST r1, r0, V_GT
    LD r1, r0, P_NIVEL
    JNZ r1, gm_try
    LI r1, 1
    ST r1, r0, P_NIVEL
gm_try:
    LI r2, 0
    LI r3, NSLOT
gm_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    JNZ r3, gm_c
    LD r1, r0, P_NIVEL
    ST r1, r0, V_GD
    SLTI r1, 2
    SEQI r1, 0
    ADDI r1, 2
    ST r1, r0, V_GN             ; nin = 2 (nivel 1) o 3 (niveles 2 y 3)
.ifnot MODO
    CALL gen_lev_plan
.endif
    LI r1, 15
    ST r1, r0, V_KIND
    LI r1, 0
    ST r1, r0, V_DOS
    ST r1, r0, V_GI
gm_m:                           ; ---- módulo i de la receta
    LD r1, r0, V_GI
    ST r1, r0, V_SLOT
.ifnot MODO
    LD r1, r0, V_GI
    JNZ r1, gm_nl
    LD r1, r0, V_GL
    JZ r1, gm_nl
    CALL gen_lev_emit           ; slot 0 con pieza levantada (los siguientes módulos encadenan sobre c7)
    JMP gm_ins
gm_nl:
.endif
    LI r3, 4
    CALL rand_n
    JZ r1, gm_sel               ; 25%: selector
    LD r1, r0, V_GI
    JNZ r1, gm_s0
    LD r3, r0, V_GN
    CALL rand_n
    ADDI r1, 1                  ; primer módulo: parte de una entrada
    JMP gm_s1
gm_s0:
    LI r1, 0                    ; los siguientes parten de la salida c7: la receta es una cadena
gm_s1:
    ST r1, r0, V_ES
    LI r3, 10
    CALL rand_n
    SLTI r1, 7
    JZ r1, gm_k                 ; 70% operando = otra entrada; 30% una constante 0..3
    LD r3, r0, V_GN
    CALL rand_n
    JMP gm_o
gm_k:
    LI r3, 4
    CALL rand_n
    ADDI r1, 7
gm_o:
    ST r1, r0, V_EO
    LI r3, 12
    CALL rand_n
    ST r1, r0, V_EP2
    CALL cand_cadena
    JMP gm_ins
gm_sel:
    LD r1, r0, V_GI
    JNZ r1, gm_a0
    LD r3, r0, V_GN
    CALL rand_n
    ADDI r1, 1
    JMP gm_a1
gm_a0:
    LI r1, 0
gm_a1:
    ST r1, r0, V_ES
    LD r3, r0, V_GN
    CALL rand_n
    ADDI r1, 1
    ST r1, r0, V_EO
    LI r3, 2
    CALL rand_n
    ST r1, r0, V_EP2
    CALL cand_selector
gm_ins:
    CALL aplicar                ; la receta también pasa por el verificador
    JNZ r1, gm_mal
    LD r1, r0, V_GI
    ADDI r1, 1
    ST r1, r0, V_GI
    LD r2, r0, V_GD
    SLT r1, r2
    JNZ r1, gm_m
    LI r1, str_gen              ; ---- ejemplos: 10 de entrenamiento + 6 de prueba
    ST r1, r0, MGEN
    LD r1, r0, V_GN
    ST r1, r0, MGEN+1
    LI r1, 10
    ST r1, r0, MGEN+2
    LI r1, 40
    ST r1, r0, MGEN+3
    LI r1, 0
    ST r1, r0, V_GK
    ST r1, r0, V_GCON
    ST r1, r0, V_GMAX
gm_e:
    LI r2, 0
    LI r4, 8
ge_clr:
    ST r2, r4, CH-1
    ADDI r4, -1
    JNZ r4, ge_clr
    LI r1, 0
    ST r1, r0, V_GJ
gm_in:
    LD r2, r0, V_GK
    SLTI r2, 10
    JNZ r2, gi_u                ; entrenamiento: uniforme 0..9
    LD r2, r0, V_GK
    ADDI r2, -10                ; t = lugar dentro de la PRUEBA
    JZ r2, gi_z                 ; t = 0: todo ceros
    LD r3, r0, V_GN
    ADDI r3, 1
    MOV r4, r2
    SLT r4, r3
    JNZ r4, gi_s                ; t = 1..nin: un solo canal distinto de cero
    MOV r4, r2
    SUB r4, r3
    JZ r4, gi_e                 ; t = nin+1: todos los canales iguales
    LI r3, 2
    CALL rand_n                 ; el resto: mitad valores chicos (0..2, donde pasan los casos raros), mitad 0..9
    JZ r1, gi_u
    LI r3, 3
    CALL rand_n
    JMP gi_w
gi_u:
    LI r3, 10
    CALL rand_n
    JMP gi_w
gi_z:
    LI r1, 0
    JMP gi_w
gi_s:
    LD r3, r0, V_GJ
    ADDI r3, 1
    SUB r3, r2
    JNZ r3, gi_z
    LI r3, 9
    CALL rand_n
    ADDI r1, 1
    JMP gi_w
gi_e:
    LD r3, r0, V_GJ
    JNZ r3, gi_e2
    LI r3, 10
    CALL rand_n
    ST r1, r0, V_GCV
gi_e2:
    LD r1, r0, V_GCV
gi_w:
    LD r2, r0, V_GJ
    ST r1, r2, CH
    LD r3, r0, V_GK
    LD r4, r0, V_GN
    ADDI r4, 1
    MUL r3, r4
    ADD r3, r2
    ST r1, r3, MGEN+4           ; y se anota en el ejemplo
    ADDI r2, 1
    ST r2, r0, V_GJ
    LD r3, r0, V_GN
    SLT r2, r3
    JNZ r2, gm_in
    CALL correr_cadena          ; la receta calcula la salida
    LD r1, r0, CH+7
    LD r3, r0, V_GK
    LD r4, r0, V_GN
    ADDI r4, 1
    MUL r3, r4
    LD r2, r0, V_GN
    ADD r3, r2
    ST r1, r3, MGEN+4
    LD r2, r0, V_GMAX
    MOV r3, r2
    SLT r3, r1
    JZ r3, ge_m
    ST r1, r0, V_GMAX
ge_m:
    LD r2, r0, V_GK
    JNZ r2, ge_c
    ST r1, r0, V_GO0
    JMP ge_n
ge_c:
    LD r2, r0, V_GO0
    SUB r2, r1
    JZ r2, ge_n
    LD r2, r0, V_GCON
    ADDI r2, 1
    ST r2, r0, V_GCON
ge_n:
    LD r1, r0, V_GK
    ADDI r1, 1
    ST r1, r0, V_GK
    SLTI r1, 50
    JNZ r1, gm_e
    LD r1, r0, V_GCON
    SLTI r1, 12
    JNZ r1, gm_mal              ; salida casi constante: no sirve como misión
    LD r1, r0, V_GMAX
    SLTI r1, 3000
    JZ r1, gm_mal               ; salidas enormes (o negativas, que dan la vuelta)
    LI r1, 0                    ; ¿la salida es siempre igual a alguna de las entradas? Entonces es una copia, no una misión
    ST r1, r0, V_GJ
gm_cj:
    LI r1, 0
    ST r1, r0, V_GK
    LI r1, 1
    ST r1, r0, V_GO0
gm_ck:
    LD r3, r0, V_GK
    LD r4, r0, V_GN
    ADDI r4, 1
    MUL r3, r4                  ; r3 = k*(nin+1)
    LD r2, r0, V_GJ
    ADD r2, r3
    LD r2, r2, MGEN+4           ; entrada j del ejemplo k
    LD r1, r0, V_GN
    ADD r3, r1
    LD r3, r3, MGEN+4           ; salida del ejemplo k
    SUB r2, r3
    JZ r2, gm_cn
    LI r1, 0
    ST r1, r0, V_GO0
gm_cn:
    LD r1, r0, V_GK
    ADDI r1, 1
    ST r1, r0, V_GK
    SLTI r1, 50
    JNZ r1, gm_ck
    LD r1, r0, V_GO0
    JNZ r1, gm_mal              ; idéntica a la entrada j: se descarta
    LD r1, r0, V_GJ
    ADDI r1, 1
    ST r1, r0, V_GJ
    LD r2, r0, V_GN
    SLT r1, r2
    JNZ r1, gm_cj
    JMP gm_ok
gm_mal:
    LD r1, r0, V_GT
    ADDI r1, 1
    ST r1, r0, V_GT
    SLTI r1, 12
    JNZ r1, gm_try              ; se descarta y se inventa otra receta
gm_ok:
    LI r1, str_genh
    CALL puts
    LD r1, r0, P_NIVEL
    CALL putn
    LI r1, str_genh2
    CALL puts
    CALL imprimir_cadena        ; la receta (solo para el informe: el resolutor nunca la lee)
    LI r1, SAVEC
    LI r2, P_EST
    LI r3, 160
    CALL copiar                 ; se restaura la cadena del sistema
    POP lr
    RET

elegir_inicio:                  ; misión nueva: ¿la cadena heredada, o reconstruir desde cero de forma voraz?
    PUSH lr
    CALL evaluar
    ST r1, r0, V_E1
    LI r2, MODO
    JZ r2, ein_c
    LD r1, r0, V_E1
    JNZ r1, ein_c
    CALL validar_prueba         ; modo interactivo: si la cadena heredada ya resuelve (y generaliza), no se busca de nuevo
    JNZ r1, ein_c
    LI r1, 0
    POP lr
    RET
ein_c:
    LI r1, P_EST
    LI r2, SAVEC
    LI r3, 160
    CALL copiar                 ; se guarda la cadena heredada completa
    LI r2, MODO
    JZ r2, ein_nc
    CALL buscar_capa            ; modo interactivo: primero ¿una capa sobre una política ya aprendida lo resuelve?
    JNZ r1, ein_nv
ein_nc:
    LI r2, 0
    LI r3, NSLOT
ein_l:
    ADDI r3, -1
    ST r2, r3, P_EST
    JNZ r3, ein_l               ; cadena vacía
    LI r1, GREEDY_INICIO
    JZ r1, ein_nv
    CALL es_multi
    JZ r1, ein_nv
    CALL voraz_multi
ein_nv:
    CALL evaluar                ; aptitud de la cadena vacía (o de la reconstruida)
    LD r2, r0, V_E1
    MOV r3, r1
    SLT r3, r2
    JNZ r3, ein_f               ; mejor que la heredada: se queda
    LI r1, SAVEC                ; si no, se restaura la heredada
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LD r1, r0, V_E1
ein_f:
    POP lr
    RET

corte_cadena:                   ; -> r1 = 1 si hay que apagar antes de encadenar la misión siguiente
    LIW r2, LIM_PASOS           ; modo normal: el mismo tope que en 'bucle'
    LI r3, MODO
    JZ r3, cc_u
    LIW r2, LIM_CADENA          ; modo interactivo: más temprano, porque cada búsqueda nueva puede costar ~700M
cc_u:
    LD r1, r0, CLOCK
    SLT r1, r2
    SEQI r1, 0
    RET

mision_cumplida:
    PUSH lr
    LI r1, PODAR
    JZ r1, mc_np
    CALL podar                  ; consolidar: quedarse solo con lo imprescindible
mc_np:
    LI r1, 1
    CALL gen_resultado          ; (si era una misión inventada, ajusta la dificultad)
    LI r1, str_cumplida
    CALL puts
    LD r1, r0, P_MIS
    CALL putn
    LI r1, str_enciclo
    CALL puts
    LD r1, r0, P_CICLO
    CALL putn
    LI r1, str_pok
    CALL puts
    CALL putnl
    CALL imprimir_cadena
    CALL biblioteca_guardar     ; las piezas que sirvieron pasan a la biblioteca
.ifnot MODO
    CALL rlib_guardar           ; y las piezas limpias de 1-2 entradas a la tabla del levantamiento
.endif
    CALL fijar_record           ; y la cadena consolidada pasa a ser el estado a conservar
    LI r1, MODO
    JZ r1, mc_nb
    CALL cache_guardar          ; modo interactivo: la cadena (slots 0..3) pasa a la caché ciega, sin mirar de qué tipo era la misión
mc_nb:
    LD r1, r0, P_MIS
    MOV r2, r1
    SLTI r2, NMIS
    JZ r2, mc_ng                ; las misiones inventadas no se anotan en la máscara
    LI r2, 1
    SHL r2, r1
    LD r3, r0, P_RESUELTAS
    OR r3, r2
    ST r3, r0, P_RESUELTAS
mc_ng:
    ADDI r1, 1
    ST r1, r0, P_MIS
    LI r2, 0
    ST r2, r0, P_CMIS
    SLTI r1, NTOT
    JZ r1, mc_f
    CALL preparar_gen
    CALL elegir_inicio
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    CALL fijar_record
    LI r2, 0
    ST r2, r0, P_SINMEJ
    LD r1, r0, P_BEST           ; (fijar_record pisa r1: se vuelve a leer el error)
    JNZ r1, mc_n
    CALL validar_prueba
    JNZ r1, mc_sobre            ; entrenamiento perfecto pero falla la prueba: no cuenta
    CALL guardar_estado         ; lo resuelto hasta acá queda en disco aunque la máquina corte a mitad de la cadena
    CALL corte_cadena
    JZ r1, mc_seg
    POP lr
    JMP sin_pasos               ; presupuesto del arranque agotado: apagado limpio, el próximo arranque sigue desde acá
mc_seg:
    POP lr
    JMP mision_cumplida         ; la cadena actual ya resuelve la siguiente
mc_sobre:
    LI r1, 1
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
mc_n:
    CALL imprimir_mision
mc_f:
    CALL guardar_estado
    POP lr
    RET

; =====================================================================
;  MEMORIA PERSISTENTE (disco)
; =====================================================================
cargar_estado:                  ; -> r1 = 1 si había memoria guardada
    LI r2, 0
cg_l:
    MOV r1, r2
    ADDI r1, SAVE_SEC
    ST r1, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ADDI r1, PERS
    ST r1, r0, DISK_ADDR
    LI r1, 1
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, PERS_SECT
    JNZ r1, cg_l
    LD r1, r0, P_MAGIC
    LIW r2, MAGIC
    SEQ r1, r2
    RET
guardar_estado:                 ; se guarda el mejor estado conocido, no el que está explorando
    PUSH lr
    CALL volver_al_record
    POP lr
    LI r2, 0
gd_l:
    MOV r1, r2
    ADDI r1, SAVE_SEC
    ST r1, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ADDI r1, PERS
    ST r1, r0, DISK_ADDR
    LI r1, 2
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, PERS_SECT
    JNZ r1, gd_l
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

.if TECLADO
; =====================================================================
;  MODO TECLADO (solo con -D TECLADO=1, sobre MODO=0): una PERSONA da los ejemplos por el teclado.
;  El sistema los guarda como una misión en MGEN, busca la receta con el mismo buscador de siempre
;  y después responde a entradas nuevas. Usa KEY_WAIT: esperar a la persona cuesta 1 paso.
; =====================================================================
.equ KEY_WAIT,  0xFF41
.equ TKB,       0x6000           ; línea tecleada (hasta 60 caracteres)
.equ TKN,       0x6080           ; números leídos de la línea (hasta 4)
.equ TKV,       0x6090
.equ TK_LEN,    TKV              ; largo de la línea (en tk_linea)
.equ TK_CNT,    TKV+1            ; cuántos números tiene la línea
.equ TK_NIN,    TKV+2            ; entradas del problema (1..3)
.equ TK_K,      TKV+3            ; ejemplos cargados
.equ TK_I,      TKV+4
.equ TK_ACC,    TKV+5
.equ TK_IN,     TKV+6
.equ TK_NEG,    TKV+7
.equ TK_BIG,    TKV+8
.equ TK_NT,     TKV+9            ; ejemplos reservados para PRUEBA (0 o 2), siempre los últimos de MGEN
.equ TK_CONF,   TKV+10           ; 1 = la persona confirmó (probó y no corrigió) la regla actual
.equ TK_HAY,    TKV+11           ; 1 = se encontró memoria de una sesión anterior
.equ TK_MEM,    TKV+12           ; reglas recordadas al arrancar
.equ TK_KM,     TKV+14           ; 0 = constantes 0..3 (primera búsqueda), 1 = constantes 0..15 (si la primera falla)
.equ TK_ASEL,   TKV+13           ; buscar_pares: 1 = el primer paso A es un selector máx/mín (segunda pasada)
.equ TMAGIC,    0x53595357       ; formato propio del modo teclado: nunca se confunde con un disco de acertijos
.equ TKLD,      0x6400           ; búfer (1024 palabras) donde se lee la memoria guardada
.equ TKS,       0x60A0           ; entradas de la última prueba (TKN se pisa al leer la corrección)
; --- segundo resultado intermedio (tk26): variables y tablas en RAM alta (0x8200..)
.equ TD_B,      0x8200           ; dirección de los ejemplos de la misión
.equ TD_N,      0x8201           ; entradas
.equ TD_NT,     0x8202           ; ejemplos de entrenamiento
.equ TD_NO,     0x8203           ; operandos posibles (canales + constantes)
.equ TD_NC,     0x8204           ; candidatos construidos
.equ TD_S,      0x8205
.equ TD_O,      0x8206
.equ TD_P,      0x8207
.equ TD_K,      0x8208
.equ TD_I,      0x8209
.equ TD_J,      0x820A
.equ TD_Y0,     0x820B
.equ TD_PP,     0x820C           ; operación del par que se está probando
.equ TD_A,      0x820D
.equ TD_BV,     0x820E
.equ TD_C,      0x820F           ; condición (0 = impar, 1..16 = a < k, 17..32 = a == k-17)
.equ TD_OR,     0x8210           ; 1 = se invierte la condición
.equ TD_IA,     0x8211
.equ TD_IB,     0x8212
.equ TDF,       0x8560           ; la condición vale 1/0 en cada ejemplo
.equ TD_O2,     0x8213
.equ TD_P2,     0x8214
.equ TD_O3,     0x8215
.equ TD_P3,     0x8216
.equ TD_DP,     0x8217
.equ TD_NS,     0x8218
.equ TDO,       0xBC00           ; valor de cada operando (canal o constante) en cada ejemplo (20 por operando)
.equ TDW,       0xBE00           ; vector del segundo paso
.equ TDS,       0xC000           ; conjunto de huellas (8192) para no repetir vectores
.equ TD_DS,     0x8219
.equ TD_FD,     0x821A
.equ TD_ID,     0x821B
.equ TD_Q,      0x821C
.equ TDG,       0xE000           ; valor 0/1 de cada condición (66) en cada ejemplo (20 por condición)
.equ TDVL,      0xE600           ; 1 = la condición separa los ejemplos
.equ TDAA,      0xE700           ; mejor expresión hallada para la rama "verdadera" de cada condición
.equ TDBB,      0xE800           ; ... para la rama "falsa"
.equ TDY,       0xE900           ; salida esperada de cada ejemplo
.equ TDD,       0x8240           ; descriptor de cada candidato: fuente | operando<<2 | operación<<7
.equ TDT,       0x8600           ; valores de cada candidato sobre los ejemplos (20 por candidato)
.equ TK_MAXEJ,  20               ; 20 ejemplos x 4 palabras + cabecera caben en MGEN (96 palabras)

tk_iniciar:                     ; estado mínimo: biblioteca sembrada y pesos; la misión vive en MGEN
    PUSH lr
    LI r2, 65                   ; tk63: el resto del programa (el sector n va a la direccion n * 256, como los que lee el cargador) ; tk66: tambien del 65 al 67
tki_b:
    ST r2, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ST r1, r0, DISK_ADDR
    LI r1, 1
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    MOV r1, r2
    SEQI r1, 68
    JZ r1, tki_b2
    LI r2, B2_SEC
tki_b2:
    MOV r1, r2
    SLTI r1, B2_FIN
    JNZ r1, tki_b
    CALL cf_inicio              ; tk67: lo que en el disco va en otro lado
    CALL tk_cargar              ; ¿hay memoria de una sesión anterior? (se lee a un búfer, no se pisa nada)
    ST r1, r0, TK_HAY
    LI r1, 0
    LI r2, 1024
tki_l:
    ADDI r2, -1
    ST r1, r2, PERS
    JNZ r2, tki_l
    LIW r1, TMAGIC
    ST r1, r0, P_MAGIC
    LIW r1, SEED0
    ST r1, r0, P_SEED
    CALL rlib_semillas
    CALL tk_semillas            ; piezas extra para que el modo teclado pueda armar bucles
    LI r1, 4
    LI r2, NKIND
tki_p:
    ADDI r2, -1
    ST r1, r2, P_PESOS
    JNZ r2, tki_p
    LI r1, NMIS
    ST r1, r0, P_MIS
    LI r1, 1
    ST r1, r0, P_NIVEL
    LD r1, r0, TK_HAY
    JZ r1, tki_f
    LI r1, TKLD+800             ; P_RLIB - PERS = 800: solo se recuperan las piezas aprendidas (la semilla y lo demás se rehacen)
    LI r2, P_RLIB
    LI r3, 224                  ; RL_N * RL_ENT = 18 * 12, y tk51: el historial de metodos (8)
    CALL copiar
    CALL lg_cargar              ; tk53: las reglas largas
    LI r1, TKLD+256             ; tk62: los metodos propios
    LI r2, MPL
    LI r3, 61                   ; 1 + 5 * MPL_MAX
    CALL copiar
    LD r1, r0, MPL
    SLTI r1, MPL_MAX+1
    JNZ r1, tki_f
    ST r0, r0, MPL
tki_f:
    CALL p2_iniciar             ; tk63
    CALL mp_id
    CALL tk_contar
    ST r1, r0, TK_MEM
    LI r1, 0
    ST r1, r0, TK_CONF
    POP lr
    RET

tk_cargar:                      ; lee PERS_SECT sectores desde SAVE_SEC al búfer TKLD -> r1 = 1 si traen TMAGIC
    LI r2, 0
tkl_l:
    MOV r1, r2
    ADDI r1, SAVE_SEC
    ST r1, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ADDI r1, TKLD
    ST r1, r0, DISK_ADDR
    LI r1, 1
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, PERS_SECT
    JNZ r1, tkl_l
    LD r1, r0, TKLD
    LIW r2, TMAGIC
    SEQ r1, r2
    RET

tk_contar:                      ; -> r1 = piezas aprendidas (las entradas 12.. ocupadas de P_RLIB)
    LI r1, 0
    LI r2, 12
tkq_l:
    MOV r3, r2
    MULI r3, RL_ENT
    LD r3, r3, P_RLIB
    JZ r3, tkq_n
    ADDI r1, 1
tkq_n:
    ADDI r2, 1
    MOV r3, r2
    SLTI r3, RL_N
    JNZ r3, tkq_l
    LI r2, 0                    ; tk53: y las reglas largas
tkq_g:
    LD r3, r0, LG
    SUB r3, r2
    JZ r3, tkq_f
    LD r3, r2, LG_D
    ADD r2, r3
    ADDI r1, 1
    JMP tkq_g
tkq_f:
    RET

tk_salir:                       ; al terminar: si la persona confirmó la regla, se recuerda y se guarda en disco
    PUSH lr
    CALL pr_salir               ; tk63: si era un problema pendiente, ya no
    ST r0, r0, TK_ESC           ; tk51
    ST r0, r0, MT_ANOTO
    LD r1, r0, TK_CONF
    JZ r1, tks_x
    LD r1, r0, TK_NT
    JNZ r1, tks_ok              ; con ejemplos reservados la regla ya pasó una comprobación sobre ejemplos que no usó
    LI r1, str_tkp6             ; con menos de 6 ejemplos no hay reservados: puede ser una regla casual, no se guarda
    CALL puts
    JMP tks_x
tks_ok:
    CALL tk_anotar              ; tk51: el metodo de la regla confirmada entra al historial
    LD r1, r0, CZ_ON            ; tk43: la cruz no se guarda (ni tk_recadena ni rlib_guardar)
    JNZ r1, tks_n5
    LD r1, r0, CL_ON            ; tk46: el tope / piso tampoco (se guardaría E sin el corte)
    JNZ r1, tks_n5
    LD r1, r0, MP_S             ; tk62: se guarda el metodo, no la regla
    JNZ r1, tks_mp
    LD r1, r0, CR_ON            ; tk63: la regla, como un paso nuevo
    JNZ r1, tks_cr
    LD r1, r0, LG_HIT           ; tk53: salio de las reglas largas: ya se sabe que no tiene forma corta
    JNZ r1, tks_lg
    LD r1, r0, DR_SHOW
    MOV r2, r1
    SEQI r2, 5                  ; tk41: la tabla de td_per tambien intenta convertirse en cadena (a mod 5 sigue guardandose)
    SEQI r1, 1
    OR r1, r2
    JZ r1, tks_o2
    CALL rl_minima              ; tk49: si la regla deducida es un polinomio, su forma minima exacta (sin buscar)
    JZ r1, tks_o2
    ADDI r1, -2
    JZ r1, tks_o2               ; tk52: es un polinomio de grado 1-2 y se probo que no tiene forma de 1-2 pasos
    CALL tk_reloj               ; tk47: sin tiempo no se busca la forma equivalente
    JNZ r1, tks_o2
    CALL rc_directa             ; tk52: modulo, xor o tabla -> todas las formas de 1-2 pasos, directo (antes tk_recadena)
tks_o2:
    CALL tk_contar
    ST r1, r0, TK_MEM           ; cuántas había antes
    CALL rlib_guardar
    CALL rl_mas                 ; tk49: sin la plantilla, se guarda la forma minima exacta; vuelve la cadena original
    CALL tk_contar
    LD r2, r0, TK_MEM
    SUB r1, r2
    JNZ r1, tks_g
    CALL rl_avisos              ; tk49: se olvido una para guardarla / ya la recordaba -> r1 = 0 si ya aviso
    JZ r1, tks_x
tks_lg:
    CALL lg_guardar             ; tk53: no entra en P_RLIB: se guarda tal como se encontro
    JZ r1, tks_x
tks_n5:
    LD r1, r0, MI_GU            ; tk66: se guardo con nombre
    JNZ r1, tks_x
    LI r1, str_tkp5             ; no era de las que se pueden recordar (o ya estaba): no hay nada que guardar
    CALL puts
    JMP tks_x
tks_mp:
    CALL mp_guardar
    JMP tks_x
tks_cr:
    CALL cr_guardar
    JMP tks_x
tks_g:
    CALL tk_escribir            ; tk50: la escritura de PERS es una sola rutina
    LI r1, str_tkp3
    CALL puts
    CALL tk_contar
    CALL putn
    LI r1, str_tkp4
    CALL puts
tks_x:
    LD r1, r0, MT_ANOTO         ; tk51: el historial cambio y nada escribio el disco: se escribe
    JZ r1, tks_x2
    LD r1, r0, TK_ESC
    JNZ r1, tks_x2
    CALL tk_escribir
tks_x2:
    CALL pr_final               ; tk63: si queda tiempo, practica con los pendientes
    POP lr
    RET


tk_semillas:                    ; piezas 4..9 de P_RLIB: "siempre 1" y "impar" (unarias), suma y producto (binarias de 1 slot)
    PUSH lr
    LI r1, 1                    ; 4: c0 OR 1  (filtro que siempre pasa)
    ST r1, r0, P_RLIB+48
    ST r1, r0, P_RLIB+49
    LI r1, P_RLIB+50
    LI r2, CH
    LI r3, OP_LI
    LI r4, 1
    LI r5, OP_OR
    CALL rl_slot
    LI r1, 1                    ; 5: c1 ADD c0
    ST r1, r0, P_RLIB+60
    LI r1, 2
    ST r1, r0, P_RLIB+61
    LI r1, P_RLIB+62
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_ADD
    CALL rl_slot
    LI r1, 1                    ; 6: c1 MUL c0
    ST r1, r0, P_RLIB+72
    LI r1, 2
    ST r1, r0, P_RLIB+73
    LI r1, P_RLIB+74
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_MUL
    CALL rl_slot
    LI r1, 1                    ; 7: c0 AND 1  (impar)
    ST r1, r0, P_RLIB+84
    ST r1, r0, P_RLIB+85
    LI r1, P_RLIB+86
    LI r2, CH
    LI r3, OP_LI
    LI r4, 1
    LI r5, OP_AND
    CALL rl_slot
    LI r1, 1                    ; 8: c0 MUL c0  (cuadrado: sin esto a*a+b*b no sale en frío)
    ST r1, r0, P_RLIB+96
    ST r1, r0, P_RLIB+97
    LI r1, P_RLIB+98
    LI r2, CH
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_MUL
    CALL rl_slot
    LI r1, 1                    ; 9: c0 ADD c0  (doble)
    ST r1, r0, P_RLIB+108
    ST r1, r0, P_RLIB+109
    LI r1, P_RLIB+110
    LI r2, CH
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_ADD
    CALL rl_slot
    LI r1, 2                    ; 10: (c0 AND 1) XOR 1  (es par; 2 slots: con MAPRED y ADD cuenta cuántos son pares)
    ST r1, r0, P_RLIB+120
    LI r1, 1
    ST r1, r0, P_RLIB+121
    LI r1, P_RLIB+122
    LI r2, CH
    LI r3, OP_LI
    LI r4, 1
    LI r5, OP_AND
    CALL rl_slot
    LI r1, P_RLIB+127
    LI r2, CH+7
    LI r3, OP_LI
    LI r4, 1
    LI r5, OP_XOR
    CALL rl_slot
    LI r1, 1                    ; 11: c1 SUB c0  (resta: con MAPRED da f(a) - f(b), p.ej. a*a - b*b)
    ST r1, r0, P_RLIB+132
    LI r1, 2
    ST r1, r0, P_RLIB+133
    LI r1, P_RLIB+134
    LI r2, CH+1
    LI r3, OP_LD
    LI r4, CH
    LI r5, OP_SUB
    CALL rl_slot
    POP lr
    RET

tk_linea:                       ; (tk69: con el robot prendido, contesta el) lee una línea (eco, Backspace) -> r1 = largo, o 0xFFFFFFFF si se cerró la entrada
    PUSH lr
    LD r1, r0, RB_ON            ; tk69
    JNZ r1, RB_TAL
    LI r1, 0
    ST r1, r0, TK_LEN
tl_l:
    LD r1, r0, KEY_WAIT
    JZ r1, tl_eof
    MOV r2, r1
    SEQI r2, 10
    JNZ r2, tl_fin
    MOV r2, r1
    SEQI r2, 8
    JNZ r2, tl_bs
    MOV r2, r1
    SEQI r2, 127
    JNZ r2, tl_bs
    MOV r2, r1
    SLTI r2, 32
    JNZ r2, tl_l                ; controles: se ignoran
    MOV r2, r1
    SLTI r2, 127
    JZ r2, tl_l                 ; fuera de ASCII imprimible: se ignora
    LD r2, r0, TK_LEN
    MOV r3, r2
    SLTI r3, 60
    JZ r3, tl_l                 ; línea llena
    ST r1, r2, TKB
    ADDI r2, 1
    ST r2, r0, TK_LEN
    CALL putc                   ; eco
    JMP tl_l
tl_bs:
    LD r2, r0, TK_LEN
    JZ r2, tl_l
    ADDI r2, -1
    ST r2, r0, TK_LEN
    LI r1, 8
    CALL putc
    LI r1, 32
    CALL putc
    LI r1, 8
    CALL putc
    JMP tl_l
tl_fin:
    CALL putnl
    LD r1, r0, TK_LEN
    POP lr
    RET
tl_eof:
    LIW r1, 0xFFFFFFFF
    POP lr
    RET

tn_cerrar:                      ; termina el número en curso (si hay)
    LD r1, r0, TK_IN
    JZ r1, tnc_f
    LD r2, r0, TK_CNT
    MOV r3, r2
    SLTI r3, 4
    JZ r3, tnc_c
    LD r1, r0, TK_ACC
    ST r1, r2, TKN
tnc_c:
    MOV r3, r2
    SLTI r3, 8
    JZ r3, tnc_x                ; se sigue contando hasta 8 para detectar líneas con números de más
    ADDI r2, 1
    ST r2, r0, TK_CNT
tnc_x:
    LI r1, 0
    ST r1, r0, TK_IN
    ST r1, r0, TK_ACC
tnc_f:
    RET

tk_numeros:                     ; separa la línea en números (cualquier otro carácter separa) -> TK_CNT, TKN
    PUSH lr
    LI r1, 0
    ST r1, r0, TK_CNT
    ST r1, r0, TK_I
    ST r1, r0, TK_IN
    ST r1, r0, TK_ACC
    ST r1, r0, TK_NEG
    ST r1, r0, TK_BIG
tn_l:
    LD r1, r0, TK_I
    LD r2, r0, TK_LEN
    SLT r1, r2
    JZ r1, tn_end
    LD r1, r0, TK_I
    LD r3, r1, TKB
    ADDI r1, 1
    ST r1, r0, TK_I
    ADDI r3, -48
    MOV r5, r3
    SLTI r5, 10                 ; sin signo: lo que no es dígito da un valor enorme
    JZ r5, tn_nd
    LD r2, r0, TK_ACC
    MOV r5, r2
    SLTI r5, 6000
    JNZ r5, tn_ok
    LI r5, 1
    ST r5, r0, TK_BIG           ; con otro dígito pasaría de 59999
    JMP tn_marca
tn_ok:
    MULI r2, 10
    ADD r2, r3
    ST r2, r0, TK_ACC
tn_marca:
    LI r5, 1
    ST r5, r0, TK_IN
    JMP tn_l
tn_nd:
    MOV r5, r3
    ADDI r5, 3                  ; '-' (45) - 48 = -3
    JNZ r5, tn_nd2
    LI r5, 1
    ST r5, r0, TK_NEG
tn_nd2:
    CALL tn_cerrar
    JMP tn_l
tn_end:
    CALL tn_cerrar
    LD r1, r0, TK_NEG
    JZ r1, tn_r2
    LI r1, str_tkg
    CALL puts
    LI r1, 99
    ST r1, r0, TK_CNT           ; la línea no vale
tn_r2:
    LD r1, r0, TK_BIG
    JZ r1, tn_ret
    LI r1, str_tkz
    CALL puts
    LI r1, 99
    ST r1, r0, TK_CNT
tn_ret:
    POP lr
    RET

modo_teclado:
    PUSH lr
    LI r1, str_tk0
    CALL puts
    LD r1, r0, TK_MEM
    JZ r1, tk_pn0
    LI r1, str_tkp1
    CALL puts
    LD r1, r0, TK_MEM
    CALL putn
    LI r1, str_tkp2
    CALL puts
tk_pn0:
    LD r1, r0, MPL              ; tk62
    JZ r1, tk_pn
    LI r1, str_mpd
    CALL puts
    LD r1, r0, MPL
    CALL putn
    LI r1, str_mp3
    CALL puts
tk_pn:
    CALL pr_inicio              ; tk63: reglas para usar como paso, y problemas pendientes
    CALL mi_inicio              ; tk66: las misiones con nombre
tk_pq:
    CALL mg_preg                ; tk68: trae la parte de las misiones grandes, y pregunta
tk_pq2:
    CALL ov_linea               ; (o sigue con la linea que traia)
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mi_lee                 ; tk66: escribio un nombre?
    JNZ r1, mi_nom
    CALL tk_numeros
    LD r1, r0, TK_CNT
    ADDI r1, -1
    JZ r1, tk_pn1
    LI r1, str_tkm
    CALL tk_err
    JMP tk_pq
tk_pn1:
    CALL pe_contar              ; tk63: 0 = practicar con los pendientes (si hay)
    LD r2, r0, TKN
    JNZ r2, tk_pn2
    JNZ r1, pr_modo
    LI r1, str_pcn
    CALL puts
tk_pn2:
    LD r1, r0, TKN
    MOV r2, r1
    ADDI r2, -1
    SLTI r2, 3                  ; 1, 2 o 3
    JNZ r2, tk_pn3
    LI r1, str_tkm
    CALL ov_num                 ; tk68: con 4 a 6, lo arma con lo que sabe
    JMP tk_pq
tk_pn3:
    LD r1, r0, TKN
    ST r1, r0, TK_NIN
    LI r1, 0
    ST r1, r0, TK_K
tk_pe:
    CALL pq_aviso               ; tk65: con 5 ya alcanza
    LI r1, str_tk2
    CALL puts
    LD r1, r0, TK_K
    ADDI r1, 1
    CALL putn
    LI r1, str_tk3
    CALL puts
    CALL tk_linea
rb_s1:
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JNZ r1, tk_pe2
    LD r2, r0, TK_K             ; línea vacía: listo (si ya hay suficientes)
    SLTI r2, 3
    JZ r2, tk_res
    LI r1, str_tk4
    CALL puts
    JMP tk_pe
tk_pe2:
    CALL tk_numeros
    LD r1, r0, TK_NIN
    ADDI r1, 1
    LD r2, r0, TK_CNT
    SUB r2, r1
    JZ r2, tk_pe3
    LI r1, str_tk5
    CALL tk_err
    JMP tk_pe
tk_pe3:
    LD r2, r0, TK_K             ; se guarda: MGEN+4 + k*(nin+1) + j
    MUL r2, r1                  ; r1 = nin+1
    ADDI r2, MGEN+4
    LI r3, 0
tk_pg:
    LD r4, r3, TKN
    ST r4, r2, 0
    ADDI r2, 1
    ADDI r3, 1
    MOV r4, r3
    SLT r4, r1
    JNZ r4, tk_pg
    LD r2, r0, TK_K
    ADDI r2, 1
    ST r2, r0, TK_K
    MOV r3, r2
    SLTI r3, TK_MAXEJ
    JNZ r3, tk_pe
tk_res:                         ; ---- hay ejemplos: se busca la regla
    ST r0, r0, SG_NH
    CALL pq_ini                 ; tk65: con menos de 9, el resto lo pregunta el
    CALL tk_reservar
    CALL aj_buscar               ; tk70
    JZ r1, tk_si
tk_nq:
    CALL mg_nada                ; tk65, tk68
    JZ r1, tk_si
    LD r1, r0, MI_US            ; tk66
    JNZ r1, mi_falla
    CALL mg_nuevo               ; tk68, tk63: queda como problema pendiente, y se practica con lo que queda de tiempo
    JNZ r1, tk_no
tk_si:
    CALL tk_mostrar
tk_pr:                          ; ---- probar con entradas nuevas
    CALL pq_regla               ; tk65: la elige el?
    JZ r1, tk_pu
    CALL mg_pide                ; tk66, tk68
    CALL mi_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, mi_fin               ; tk66: con nombre se guarda entera
    CALL tk_numeros
    LD r1, r0, TK_CNT
    LD r2, r0, TK_NIN
    SUB r1, r2
    JZ r1, tk_pu
    LI r1, str_tk9
    CALL tk_err
    JMP tk_pr
tk_pu:
    LI r2, 0
    LI r4, 8
tk_z:
    ST r2, r4, CH-1
    ADDI r4, -1
    JNZ r4, tk_z
    LD r3, r0, TK_NIN
tk_c:
    ADDI r3, -1
    LD r4, r3, TKN
    ST r4, r3, CH
    ST r4, r3, TKS              ; copia: TKN se pisa al leer la corrección
    JNZ r3, tk_c
    LD r1, r0, CZ_ON            ; tk43: la regla en cruz se calcula con sus dos partes
    JNZ r1, tk_czq
    CALL tk_detecta
    JZ r1, tk_ok1               ; si la regla tiene un bucle, avisa de entradas mayores a 7
    LD r3, r0, TK_NIN
tk_w:
    ADDI r3, -1
    LD r4, r3, TKS
    SLTI r4, BUCLE_M+1
    JNZ r4, tk_w2
    LI r1, str_tkw
    CALL puts
    JMP tk_ok1
tk_w2:
    JNZ r3, tk_w
tk_ok1:
    CALL correr_cadena
tk_ok2:
    CALL pq_dice                ; tk65
    JZ r1, tk_ok3
    LD r1, r0, MI_US            ; tk66: usando una que ya sabia, no pregunta si esta bien
    JNZ r1, mi_da
    LI r1, str_tka
    CALL puts
    LD r1, r0, CH+7
    CALL putn
    CALL putnl
    LI r1, str_tkd
    CALL puts
tk_ok3:
    CALL tk_linea
rb_s2:
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, pq_enter             ; Enter vacío: está bien
    LD r2, r0, TKB              ; tk65: "si" tambien
    ORI r2, 32
    SEQI r2, 115
    JNZ r2, pq_enter
    CALL tk_numeros
    LD r1, r0, TK_CNT
    ADDI r1, -1
    JZ r1, tk_cx
    CALL pq_nose                ; tk65
    JZ r1, tk_pr
    LI r1, str_tke
    CALL tk_err
    JMP tk_pr
tk_conf:                        ; la persona vio que la regla acierta: cuenta como confirmada
    LI r1, 1
    ST r1, r0, TK_CONF
    CALL pr_conf                ; tk63
    CALL pq_bien                ; tk65: si la prueba la eligio el, un ejemplo mas, y sigue
    JZ r1, tk_pr
    LD r1, r0, TK_HINT          ; tk31: si probo justo la entrada sugerida, su resultado pasa a ser un ejemplo mas
    JZ r1, tk_pr                ; (asi la busqueda puede achicar el hueco aunque la regla actual acierte)
    ADDI r1, -1
    LD r2, r0, TKS
    SUB r1, r2
    JNZ r1, tk_pr
    LD r1, r0, TK_H2            ; tk56: la sugerencia puede ser de 2 entradas
    JZ r1, tk_cfh
    ADDI r1, -1
    LD r2, r0, TKS+1
    SUB r1, r2
    JNZ r1, tk_pr
    LD r1, r0, TK_H3            ; tk63: o de 3
    JZ r1, tk_cfh
    ADDI r1, -1
    LD r2, r0, TKS+2
    SUB r1, r2
    JNZ r1, tk_pr
tk_cfh:
    LD r1, r0, CH+7
    ST r1, r0, TKN
    JMP tk_cx2
tk_cx:                          ; ---- contraejemplo: se agrega y se busca de nuevo
    LD r1, r0, TKN              ; si coincide con lo que dio el sistema, no hay nada que corregir
    LD r2, r0, CH+7
    CALL aj_dif                 ; tk70: (o queda cerca)
    JZ r1, tk_conf
    CALL pq_mal                 ; tk65
tk_cx2:
    LD r2, r0, TK_K
    MOV r3, r2
    SLTI r3, TK_MAXEJ
    JNZ r3, tk_ca
    JMP aj_lleno                ; tk70
tk_ca:
    LI r1, CA_REG
    LI r2, CA_RB
    CALL mt_guardar             ; copia de la regla actual, de los ejemplos y de como se muestra (tk62: por tabla)
    CALL tk_agrega              ; tk65: aparte
    CALL pq_busca
    JZ r1, tk_cok
    LD r1, r0, PQ_ON            ; tk65: si pregunta el, el ejemplo queda, y pide otro
    JNZ r1, tk_nq
    CALL pr_correc              ; tk63: el problema, con ese ejemplo, queda pendiente, y sigue probando
    JZ r1, tk_cok
    LD r2, r0, TK_K             ; con ese ejemplo no hay regla: se descarta y se restaura todo (sin buscar de nuevo)
    ADDI r2, -1
    ST r2, r0, TK_K
    LI r1, CA_REG
    LI r2, CA_RB
    CALL mt_volver
    LD r1, r0, MP_S             ; tk62: era de un metodo propio: con el proximo ejemplo se prueba primero
    JZ r1, tk_cmp
    LI r1, 15
    ST r1, r0, RE_ON
tk_cmp:
    LD r1, r0, CR_ON            ; tk63: o del buscador de columnas
    JZ r1, tk_cmq
    LI r1, 16
    ST r1, r0, RE_ON
tk_cmq:
    LI r1, str_tkh
    LD r2, r0, TK_SINT          ; tk47: o se corto por tiempo
    JZ r2, tk_h2
    LI r1, str_tks0
    CALL puts
    LI r1, str_tks2
tk_h2:
    CALL puts
    LI r1, str_tk7
    CALL puts
    CALL tk_ver                 ; tk43
    JMP tk_pr
tk_cok:
    LI r1, 0
    ST r1, r0, TK_CONF          ; regla nueva: hay que volver a confirmarla
    CALL tk_mostrar
    JMP tk_pr
tk_no:
    LD r1, r0, TK_SINT          ; tk47: la busqueda se corto por tiempo
    JZ r1, tk_no2
    LI r1, str_tks0
    CALL puts
    LI r1, str_tks1
    CALL puts
    JMP tk_nof
tk_no2:
    LI r1, str_tkb
    CALL puts
    LD r1, r0, TK_K             ; tk62
    SLTI r1, 10
    JZ r1, tk_no3
    LI r1, str_mpe
    CALL puts
tk_no3:
    LD r1, r0, TK_NT
    JZ r1, tk_fin
    LI r1, str_tkq
    CALL puts
tk_nof:
    CALL pr_aviso               ; tk63
tk_fin:
    LI r1, str_tkc
    CALL puts
tk_eof:
    CALL tk_salir               ; (con Ctrl-D también: si confirmó la regla, se guarda)
    JMP mg_fin                  ; tk68: otra cosa?
    LI r1, 1
    ST r1, r0, POWER
    HALT

; tk62: lo que vuelve como estaba si un contraejemplo no tiene regla: la cadena, los ejemplos y todo lo que hace falta para mostrarla
.equ CA_RB,    0x5B00           ; 778 palabras
CA_REG:     .word P_EST, 160, MGEN, 96, DR_M1, 12, TK_MET, 1, LG_HIT, 1, TK_H2, 1, FR_V, 16, LP_V, 31, PC0, 5, DQ_I, 5, Q3_M0, 7
            .word CZ_ON, CZ_TAM, MP_S, MP_TAM, CR_ON, 1, CR_BE, 32, CR_SX, 1, TK_H3, 1, 0

tk_detecta:                     ; r1 = 1 si algún módulo activo tiene un bucle: ANDI c, BUCLE_M seguido de JZ c
    LI r2, NSLOT                ; (tk44: en cualquier lugar del módulo, no solo en la 3ª palabra)
tkd_l:
    ADDI r2, -1
    LD r3, r2, P_EST
    JZ r3, tkd_n
    LD r7, r2, P_NC             ; r7 = palabras desde w hasta el final: hacen falta 2 (w y w+1)
    MOV r4, r2
    SHLI r4, 4
tkd_w:
    MOV r3, r7
    SLTI r3, 2
    JNZ r3, tkd_n
    LD r5, r4, P_MODS
    MOV r6, r5
    SHRI r6, 24
    SEQI r6, OP_ANDI
    JZ r6, tkd_x
    MOV r6, r5
    ANDI r6, 65535
    SEQI r6, BUCLE_M
    JZ r6, tkd_x
    SHRI r5, 20
    ANDI r5, 15                 ; registro del ANDI
    LI r3, OP_JZ
    SHLI r3, 4
    OR r3, r5
    LD r6, r4, P_MODS+1
    SHRI r6, 20                 ; op y registro de la palabra siguiente
    SEQ r3, r6
    JNZ r3, tkd_si
tkd_x:
    ADDI r4, 1
    ADDI r7, -1
    JMP tkd_w
tkd_n:
    JNZ r2, tkd_l
    LI r1, 0
    RET
tkd_si:
    LI r1, 1
    RET

tk_err:                         ; r1 = mensaje; no se imprime si la línea ya fue rechazada con aviso (TK_CNT = 99)
    PUSH lr
    LD r2, r0, TK_CNT
    ADDI r2, -99
    JZ r2, tke_f
    CALL puts
tke_f:
    POP lr
    RET

tk_swap:                        ; r1 = i, r2 = j: intercambia los ejemplos i y j de MGEN
    LD r3, r0, TK_NIN
    ADDI r3, 1
    MUL r1, r3
    ADDI r1, MGEN+4
    MUL r2, r3
    ADDI r2, MGEN+4
tks_l:
    LD r4, r1, 0
    LD r5, r2, 0
    ST r5, r1, 0
    ST r4, r2, 0
    ADDI r1, 1
    ADDI r2, 1
    ADDI r3, -1
    JNZ r3, tks_l
    RET

tk_agrega:                      ; un ejemplo mas (entradas TKS, salida TKN): al final del entrenamiento, antes de los reservados
    LD r1, r0, TK_NIN
    ADDI r1, 1                  ; r1 = palabras por ejemplo
    LD r2, r0, TK_K
    LD r3, r0, TK_NT
    SUB r2, r3
    MUL r2, r1
    ADDI r2, MGEN+4             ; r2 = donde va el nuevo
    MUL r3, r1                  ; r3 = palabras de los reservados: se corren un ejemplo hacia arriba
tk_cs:
    JZ r3, tk_cg0
    ADDI r3, -1
    MOV r4, r2
    ADD r4, r3
    LD r5, r4, 0
    ADD r4, r1
    ST r5, r4, 0
    JMP tk_cs
tk_cg0:
    LI r3, 0
tk_cg:
    LD r4, r3, TKS
    ST r4, r2, 0
    ADDI r2, 1
    ADDI r3, 1
    LD r4, r0, TK_NIN
    SUB r4, r3
    JNZ r4, tk_cg
    LD r4, r0, TKN
    ST r4, r2, 0                ; la salida correcta
    LD r2, r0, TK_K
    ADDI r2, 1
    ST r2, r0, TK_K
    RET

pq_huecos:                      ; tk65: PQ_Q, con cada entrada en el medio del hueco mas grande entre lo que se vio (si llega a 100, solo las dos ultimas cifras ; y si
    LD r5, r0, TK_NIN           ;    ninguna pasa de 57, tambien entre la mayor y 59: horas y minutos)
pqk_c:
    ADDI r5, -1
    LI r6, 0                    ; r6 = el hueco, r4 = el medio
    LI r7, 65535
    LD r1, r5, CR_MX
    SLTI r1, 100
    JNZ r1, pqk_0
    LI r7, 100
pqk_0:
    LD r8, r0, CR_K
    MOV r12, r5
    MULI r12, 48                ; r12 = la columna
pqk_i:
    ADDI r8, -1
    MOV r9, r12
    ADD r9, r8
    LD r9, r9, CR_V
    MOD r9, r7                  ; r9 = uno ; r11 = cuanto falta hasta el que le sigue
    LI r11, 65535
    LD r10, r0, CR_K
pqk_j:
    ADDI r10, -1
    MOV r1, r12
    ADD r1, r10
    LD r1, r1, CR_V
    MOD r1, r7
    SUB r1, r9                  ; (los menores dan un numero enorme)
    ADDI r1, -1                 ; (y los iguales tambien)
    MOV r2, r1
    SLT r2, r11
    JZ r2, pqk_n
    MOV r11, r1
pqk_n:
    JNZ r10, pqk_j
    MOV r1, r11
    SLTI r1, 65535
    JNZ r1, pqk_m
    LI r11, 58                  ; (el mayor)
    SUB r11, r9
    MOV r1, r7
    SEQI r1, 100
    XORI r1, 1
    MOV r2, r9
    SLTI r2, 58
    XORI r2, 1
    OR r1, r2
    JNZ r1, pqk_s
pqk_m:
    MOV r1, r6
    SLT r1, r11
    JZ r1, pqk_s
    MOV r6, r11
    MOV r4, r11
    ADDI r4, 1
    SHRI r4, 1
    ADD r4, r9
pqk_s:
    JNZ r8, pqk_i
    JZ r6, pqk_x                ; (no hay ninguno: queda como estaba)
    LD r1, r5, PQ_Q
    MOV r2, r1
    MOD r2, r7
    SUB r1, r2
    ADD r1, r4
    ST r1, r5, PQ_Q
pqk_x:
    JNZ r5, pqk_c
    RET

pq_rival:                       ; PQ_Q = la sugerencia (que deja de estar)
    LD r1, r0, TK_HINT
    ST r0, r0, TK_HINT
    ADDI r1, -1
    ST r1, r0, PQ_Q
    LD r1, r0, TK_H2
    ADDI r1, -1
    ST r1, r0, PQ_Q+1
    LD r1, r0, TK_H3
    ADDI r1, -1
    ST r1, r0, PQ_Q+2
    RET

tk_reservar:                    ; con 6 ejemplos o más, 2 quedan reservados para PRUEBA (los últimos de MGEN)
    PUSH lr                     ; se eligen separados (el 1 y uno del medio) para no depender del orden en que se escribieron
    LD r1, r0, TK_K
    SLTI r1, 6
    JNZ r1, tkr_0
    LI r1, 2
    ST r1, r0, TK_NT
    LD r2, r0, TK_K
    ADDI r2, -2
    LI r1, 1
    CALL tk_swap                ; el ejemplo 1 pasa al penúltimo lugar
    LD r1, r0, TK_K
    ADDI r1, -1
    LD r2, r0, TK_K
    SHRI r2, 1
    CALL tk_swap                ; uno del medio pasa al último lugar
    POP lr
    RET
tkr_0:
    LI r1, 0
    ST r1, r0, TK_NT
    POP lr
    RET

tkb_ini:                        ; (tk63: aparte, lo usa tambien la practica) la misión en MGEN con los ejemplos cargados, y nada encontrado todavia
    PUSH lr
    LI r1, str_tkn
    ST r1, r0, MGEN
    LD r1, r0, TK_NIN
    ST r1, r0, MGEN+1
    LD r1, r0, TK_K
    LD r2, r0, TK_NT
    SUB r1, r2
    ST r1, r0, MGEN+2           ; entrenamiento: todos menos los reservados
    ST r2, r0, MGEN+3           ; prueba: los últimos TK_NT (0 o 2)
    LI r1, NMIS
    ST r1, r0, P_MIS            ; (>= NMIS: la misión vive en MGEN)
    LI r1, 0
    ST r1, r0, TK_KM            ; primera búsqueda: constantes 0..3 (las reglas simples ganan a las casuales)
    ST r1, r0, TK_HINT
    ST r1, r0, TK_H2            ; tk56
    ST r1, r0, PER_SUG          ; tk42
    ST r1, r0, DR_SHOW
    ST r1, r0, CZ_ON            ; tk43
    ST r1, r0, CL_ON            ; tk46
    ST r1, r0, CL_SUB
    ST r1, r0, TK_SINT          ; tk47
    ST r1, r0, TK_MET           ; tk51: todavia ningun metodo encontro la regla
    CALL mp_id                  ; tk62
    ST r0, r0, TK_H3            ; tk63
    CALL ct_nada                ; tk64
    LD r1, r0, CLOCK
    ST r1, r0, TK_T0            ; tk47: pasos al empezar esta busqueda (guardia del tope)
    POP lr
    RET

tk_buscar:                      ; arma la misión en MGEN con los ejemplos cargados y busca -> r1 = 0 si encontró
    PUSH lr
    CALL pr_tiempo              ; tk63: si ya se uso la mitad del tiempo de este arranque, el reloj vuelve a cero
    CALL tkb_ini
    CALL cr_cero
    LI r1, str_tk6
    CALL puts
    CALL tk_reloj               ; tk47: si este arranque ya paso LIM_PASOS, no se busca
    JNZ r1, tkb_fz
    CALL tk_memoria             ; tk50: si una regla aprendida cumple todos los ejemplos, no se busca
    JZ r1, tkb_okx
    CALL pr_ya                  ; tk63: un problema pendiente, escrito de nuevo: sigue desde donde quedo ; si ya estaba resuelto, su regla
    JZ r1, tkb_okx
    CALL cf_buscar              ; tk67: la forma de algo que ya sabe, con otros numeros
    JZ r1, tkb_okx
    LD r1, r0, RE_ON            ; tk54..tk56: el metodo (12 proporcion, 13 condicional) que ya sirvio en esta sesion se prueba primero
    JZ r1, tkb_mt
    ST r1, r0, TK_MET
    MOV r2, r1
    SEQI r2, 12
    JNZ r2, tkb_fr
    MOV r2, r1
    SEQI r2, 14
    JNZ r2, tkb_lp
    MOV r2, r1
    SEQI r2, 15
    JNZ r2, tkb_mp
    MOV r2, r1
    SEQI r2, 16
    JNZ r2, tkb_cr
    MOV r2, r1
    SEQI r2, 17
    JNZ r2, tkb_ct
    CALL td_si                  ; tk56: (r1 = 13: admite constantes)
    JMP tkb_fr2
tkb_mp:
    CALL mp_otra                ; tk62
    JMP tkb_fr2
tkb_cr:
    CALL cr_otra                ; tk63
    JMP tkb_fr2
tkb_ct:
    CALL ct_otra                ; tk64
    JMP tkb_fr2
tkb_lp:
    CALL lp_buscar              ; tk58
    JMP tkb_fr2
tkb_fr:
    CALL td_frac
tkb_fr2:
    JZ r1, tkb_okx
    ST r0, r0, TK_MET
    ST r0, r0, RE_ON            ; ya no cumple: no se insiste
tkb_mt:
    CALL tk_metodos             ; tk51: si el historial lo pide, primero los metodos deducidos
    JZ r1, tkb_okx
tkb_t:
    LI r2, 0
    LI r3, NSLOT
tkb_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, tkb_c
    LI r3, 160
tkb_g:                          ; BESTG vacío: si todos los intentos memorizan, no queda una cadena vieja
    ADDI r3, -1
    ST r2, r3, BESTG
    JNZ r3, tkb_g
    CALL voraz_multi
    CALL evaluar
    JNZ r1, tkb_r
    CALL validar_prueba         ; ¿también acierta los ejemplos reservados? (con n_test = 0 devuelve 0)
    JNZ r1, tkb_r
    CALL podar                  ; sin módulos inútiles
    LD r2, r0, TK_KM
    JNZ r2, tkb_ok
    LD r2, r0, TK_NIN
    SEQI r2, 1
    JZ r2, tkb_ok
    CALL tk_segunda             ; tk32: ¿hay otra regla distinta (constantes 0..15) que tambien acierte? -> sugerencia
    ST r0, r0, TK_SINT          ; tk47: la regla ya estaba hallada (un corte en la segunda opinion no la anula)
tkb_ok:
    CALL cr_revisa              ; tk63: una cadena larga: hay algo mas sencillo?
    JZ r1, tkb_m16
    LD r1, r0, TK_KM            ; tk51: la voraz (metodo 1 en la 1a pasada, 7 en la 2a)
    MULI r1, 6
    ADDI r1, 1
    JMP tkb_met
tkb_okx:                        ; tk51: la memoria o un metodo probado primero (TK_MET ya anotado)
    LI r1, 0
    JMP tkb_f
tkb_met:                        ; tk51: r1 = metodo que encontro la regla
    ST r1, r0, TK_MET
    LI r1, 0
    JMP tkb_f
tkb_r:
    CALL tk_reloj               ; tk47: sin tiempo, la busqueda termina aca
    JNZ r1, tkb_fz
    CALL td_per                 ; tk41: tabla que se repite cada k (metodo M1 del prototipo de generacion de metodos)
    JNZ r1, tkb_rd
    LI r1, 2                    ; tk51: metodo
    JMP tkb_met
tkb_rd:
    CALL tk_reloj               ; tk47
    JNZ r1, tkb_fz
    CALL td_linea               ; tk54: una recta que baja, antes de que td_dir le encaje un modulo casual
    JNZ r1, tkb_ln
    LI r1, 3                    ; (cuenta como td_dir en el historial)
    JMP tkb_met
tkb_ln:
    CALL td_frac                ; tk55: porcentajes y proporciones, tambien antes de los modulos
    JNZ r1, tkb_lf
    LI r1, 12
    JMP tkb_met
tkb_lf:
    CALL td_dir                 ; tk30: constantes y modulo deducidos de los datos
    JNZ r1, tkb_r0
    LI r1, 3                    ; tk51: metodo
    JMP tkb_met
tkb_r0:
    CALL tk_reloj               ; tk47
    JNZ r1, tkb_fz
    CALL td_poly                ; tk34: polinomio de 1 entrada por diferencias divididas
    JNZ r1, tkb_rq
    LI r1, 4                    ; tk51: metodo
    JMP tkb_met
tkb_rq:
tkb_rq3:                        ; tk40: td_q2 se elimino (sus 9 parejas estan en q3_tab, con signo y rango mayor)
    CALL tk_reloj               ; tk47
    JNZ r1, tkb_fz
    CALL td_q3                  ; tk36: multiplicadores con signo y hasta 3 terminos (el ultimo se despeja por division exacta)
    JNZ r1, tkb_r1
    LI r1, 5                    ; tk51: metodo
    JMP tkb_met
tkb_r1:
    LD r1, r0, CL_SUB           ; tk56: con 2 o 3 entradas, un condicional de dos expresiones (antes que tk_dos, lo mas caro)
    LD r2, r0, TK_KM
    OR r1, r2
    JNZ r1, tkb_s1
    CALL mp_propios             ; tk62: los metodos propios que ya tiene (r1 = 0: con las cuentas exactas)
    JZ r1, tkb_m15
    CALL lp_buscar              ; tk58: con una regla larga aprendida como pieza
    JNZ r1, tkb_l1
    LI r1, 14
    JMP tkb_met
tkb_l1:
    LD r1, r0, TK_NIN           ; tk57: tambien con 1 entrada (2: una de las partes puede ser constante)
    SEQI r1, 1
    SHLI r1, 1
    CALL td_si
    JZ r1, tkb_s13
    LI r1, 5
    CALL mp_propios             ; tk62: y con fracciones y condicionales
    JZ r1, tkb_m15
tkb_s1:
    LD r1, r0, CL_SUB           ; tk46: la búsqueda interna del tope no usa tk_dos (es lo más caro)
    SEQI r1, 2
    JNZ r1, tkb_r2
    CALL tk_reloj               ; tk47
    JNZ r1, tkb_fz
    CALL tk_dos                 ; último recurso: c6 = A(entradas) ; c7 = B(entradas) ; c7 = c7 OP c6
    JNZ r1, tkb_r2
    CALL cr_revisa              ; tk64
    JZ r1, tkb_m16
    LI r1, 6                    ; tk51: metodo
    JMP tkb_met
tkb_r2:
    LD r2, r0, CL_SUB           ; tk46: la búsqueda interna del tope es una sola pasada (constantes 0..3)
    SEQI r2, 2
    JNZ r2, tkb_f
    CALL tk_reloj               ; tk47: sin tiempo, ni segunda pasada ni cruz ni tope
    JNZ r1, tkb_fz
    LD r2, r0, TK_KM
    JNZ r2, tkb_cz              ; ya se probó con constantes 0..15: queda la cruz (tk43)
    CALL cr_sesion              ; tk63: antes de la segunda pasada, que es lo mas caro: el buscador de columnas (en tk62, mp_buscar)
    JZ r1, tkb_m16
    LI r2, 1
    ST r2, r0, TK_KM            ; segunda búsqueda: constantes 0..15
    JMP tkb_t
tkb_cz:
    LD r1, r0, CL_SUB           ; tk46: dentro de una búsqueda interna (cruz o tope) no hay ni cruz ni tope
    JNZ r1, tkb_f
    CALL tk_cruz                ; tk43: 2 entradas con los ejemplos en cruz -> G(a) y H(b) de 1 entrada
    JZ r1, tkb_m8
    CALL tk_reloj               ; tk47
    JNZ r1, tkb_fz
    CALL tk_tope                ; tk46: y = min(E, K) o y = max(E, K)
    JNZ r1, tkb_re
    LI r1, 9                    ; tk51: metodo (tope)
    JMP tkb_met
tkb_re:
    CALL ct_breve               ; tk64: un tope o un piso sobre una cuenta sencilla (el buscador de columnas, sin mirar los que estan en el tope)
    JZ r1, tkb_m16
    LI r1, 1                    ; tk56: ahora tambien con constantes y con 1 entrada
    CALL td_si
    JZ r1, tkb_s13
    CALL cr_tarde               ; tk63
    JZ r1, tkb_m16
    LI r1, 5
    CALL mp_buscar              ; tk62: nada sirvio: arma un metodo nuevo, tambien con fracciones y condicionales
    JNZ r1, tkb_f
tkb_m15:
    LD r2, r0, MP_S             ; (sin pasos, una recta de precios grandes: cuenta como td_q3)
    LI r1, 5
    JZ r2, tkb_met
    LI r1, 15
    JMP tkb_met
tkb_s13:
    LI r1, 13
    JMP tkb_met
tkb_m16:
    LI r1, 16                   ; tk63
    JMP tkb_met
tkb_m8:
    LI r1, 8                    ; tk51: metodo (cruz)
    JMP tkb_met
tkb_fz:                         ; tk47: busqueda cortada por tiempo (TK_SINT = 1)
    LI r1, 1
tkb_f:
    JNZ r1, tkb_fx              ; tk42: si la busqueda tuvo exito, no hay otra sugerencia, la regla no es la tabla
    LD r2, r0, PER_SUG          ; y quedan sugerencias en la sesion: se pide un ejemplo de la clase que falta
    JZ r2, tkb_fx
    LD r3, r0, TK_HINT
    JNZ r3, tkb_fx
    LD r3, r0, DR_SHOW
    SEQI r3, 5
    JNZ r3, tkb_fx
    LD r3, r0, SG_NH
    MOV r4, r3
    SLTI r4, 2
    JZ r4, tkb_fx
    ST r2, r0, TK_HINT
    ADDI r3, 1
    ST r3, r0, SG_NH
tkb_fx:
    JZ r1, ct_duda              ; tk64: un ejemplo mal escrito pudo llevar a una regla rebuscada
    POP lr
    RET


; =====================================================================
;  tk26: SEGUNDO RESULTADO INTERMEDIO
;  Último recurso cuando no hay regla: c6 = paso(entradas) ; c7 = paso(entradas) ; c7 = c7 OP c6
;  Cada "paso" es  entrada OP (entrada o constante).  Se calculan una sola vez los valores de todos los pasos sobre
;  los ejemplos (tabla) y se cruzan de a pares sin ejecutar la máquina; solo el par que acierta se instala y se verifica.
; =====================================================================
td_alu:                         ; r1 = operación (0..11), r2 = a, r3 = b -> r1 = a OP b  (arma la instrucción y la ejecuta)
    LD r4, r1, ALUOPS
    SHLI r4, 24
    LI r5, 18                   ; rd = r1, rs = r2
    SHLI r5, 16
    OR r4, r5
    ST r4, r0, td_stub
    MOV r1, r2
    MOV r2, r3
    JMP td_stub
td_stub:
    .word 0
    RET

td_ex:                          ; r1 = k -> r1 = dirección del ejemplo k
    LD r2, r0, TD_N
    ADDI r2, 1
    MUL r1, r2
    LD r2, r0, TD_B
    ADD r1, r2
    ADDI r1, 4
    RET

td_cand:                        ; agrega el candidato (TD_S, TD_O, TD_P): calcula su valor en cada ejemplo
    PUSH lr
    LD r1, r0, TD_NC
    LD r2, r0, TD_O
    SHLI r2, 2
    LD r3, r0, TD_S
    OR r3, r2
    LD r2, r0, TD_P
    SHLI r2, 7
    OR r3, r2
    ST r3, r1, TDD
    LI r1, 0
    ST r1, r0, TD_K
tdc_k:
    LD r1, r0, TD_K
    CALL td_ex
    ST r1, r0, TD_A
    LD r2, r0, TD_S
    ADD r2, r1
    LD r2, r2, 0                ; a = entrada S del ejemplo
    LD r3, r0, TD_O
    LD r4, r0, TD_N
    MOV r5, r3
    SLT r5, r4
    JZ r5, tdc_c
    LD r5, r0, TD_A
    ADD r3, r5
    LD r3, r3, 0                ; b = entrada O del ejemplo
    JMP tdc_a
tdc_c:
    SUB r3, r4                  ; b = constante O - nin
tdc_a:
    LD r1, r0, TD_P
    CALL td_alu
    LD r2, r0, TD_NC
    MULI r2, 20
    LD r3, r0, TD_K
    ADD r2, r3
    ST r1, r2, TDT
    LD r1, r0, TD_K
    ADDI r1, 1
    ST r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, tdc_k
    LD r1, r0, TD_NC
    ADDI r1, 1
    ST r1, r0, TD_NC
    POP lr
    RET

td_full:                        ; ¿V[I] OP V[J] == salida en TODOS los ejemplos? -> r1 = 0 si sí
    PUSH lr
    LI r1, 1
    ST r1, r0, TD_K
tdf_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tdf_ok
    LD r2, r0, TD_I
    MULI r2, 20
    LD r4, r0, TD_K
    ADD r2, r4
    LD r2, r2, TDT
    LD r3, r0, TD_J
    MULI r3, 20
    ADD r3, r4
    LD r3, r3, TDT
    LD r1, r0, TD_PP
    CALL td_alu
    ST r1, r0, TD_A
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 0                ; salida esperada
    LD r2, r0, TD_A
    SUB r1, r2
    JNZ r1, tdf_no
    LD r1, r0, TD_K
    ADDI r1, 1
    ST r1, r0, TD_K
    JMP tdf_k
tdf_ok:
    LI r1, 0
    POP lr
    RET
tdf_no:
    LI r1, 1
    POP lr
    RET

td_slot:                        ; r1 = descriptor, r2 = slot, r3 = 0: ST c7 | 1: ST c6 -> arma el paso y lo instala en el slot
    PUSH lr
    ST r2, r0, TD_A
    ST r3, r0, TD_BV
    MOV r4, r1
    ANDI r4, 3
    ADDI r4, 1
    ST r4, r0, V_ES             ; fuente: entrada S (V_ES = S+1)
    MOV r4, r1
    SHRI r4, 2
    ANDI r4, 31
    LD r5, r0, TD_N
    MOV r6, r4
    SLT r6, r5
    JNZ r6, tds_o
    SUB r4, r5
    ADDI r4, 7                  ; constante k -> código 7+k
tds_o:
    ST r4, r0, V_EO
    SHRI r1, 7
    ST r1, r0, V_EP2
    CALL cand_cadena
    LD r1, r0, TD_BV
    JZ r1, tds_c
    LD r1, r0, PRO_W+3
    LI r2, CH+6
    CALL w_setimm
    ST r1, r0, PRO_W+3          ; el resultado va a c6
tds_c:
    LD r2, r0, TD_A
    CALL td_put
    POP lr
    RET

td_put:                         ; r2 = slot: verifica PRO_W (5 palabras), lo copia y lo activa (si no pasa el verificador, no se instala)
    PUSH lr
    ST r2, r0, TD_A
    LI r1, PRO_W
    LI r2, 5
    CALL verificar
    JNZ r1, tdq_f
    LD r2, r0, TD_A
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r1, PRO_W
    LI r3, 5
    CALL copiar
    LD r2, r0, TD_A
    LI r1, 1
    ST r1, r2, P_EST
    LI r1, 5
    ST r1, r2, P_NC
tdq_f:
    POP lr
    RET

td_limpiar:                     ; apaga todos los slots
    LI r2, 0
    LI r3, NSLOT
tdl_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, tdl_c
    RET

td_instalar:                    ; instala c6 = V[J] ; c7 = V[I] ; c7 = c7 OP c6 y lo comprueba -> r1 = 0 si vale
    PUSH lr
    CALL td_limpiar
    LD r1, r0, TD_J
    LD r1, r1, TDD
    LI r2, 0
    LI r3, 1
    CALL td_slot
    LD r1, r0, TD_I
    LD r1, r1, TDD
    LI r2, 1
    LI r3, 0
    CALL td_slot
    LD r1, r0, TD_PP            ; tercer paso: c7 OP c6   (fuente c7 = 0, operando = canal 6)
    SHLI r1, 7
    LI r2, 6
    SHLI r2, 2
    OR r1, r2
    LI r2, 2
    LI r3, 0
    CALL td_slot2
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, tdi_no
    CALL validar_prueba
    JNZ r1, tdi_no
    LI r1, 0
    POP lr
    RET
tdi_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

td_slot2:                       ; como td_slot pero con fuente r3 (V_ES: 0 = c7, 7 = c6) y operando canal (< 31)
    PUSH lr
    ST r2, r0, TD_A
    MOV r4, r1
    SHRI r4, 2
    ANDI r4, 31
    ST r4, r0, V_EO
    ST r3, r0, V_ES
    SHRI r1, 7
    ST r1, r0, V_EP2
    CALL cand_cadena
    LD r2, r0, TD_A
    CALL td_put
    POP lr
    RET

tk_dos:                         ; -> r1 = 0 si instaló una regla de dos resultados intermedios
    PUSH lr
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    CALL td_build               ; tk33: tabla de candidatos (TD_NO, TD_NC, TDD, TDT)
    CALL tk_reloj               ; tk47: la tabla quedo a medias
    JNZ r1, tdp_sin
    LD r1, r0, TD_B             ; salida esperada del primer ejemplo (descarte rápido)
    JMP tdd_y0
td_build:                       ; construye la tabla de pasos simples sobre los ejemplos (depende de TK_KM)
    PUSH lr
    LD r2, r0, TD_N
    LD r3, r0, TK_KM
    JZ r3, tdd_k4
    ADDI r2, 16
    JMP tdd_k5
tdd_k4:
    ADDI r2, 4
tdd_k5:
    ST r2, r0, TD_NO
    LI r1, 0
    ST r1, r0, TD_NC
    ST r1, r0, TD_S
tdd_s:
    LI r1, 0
    ST r1, r0, TD_O
tdd_o:
    CALL tk_reloj               ; tk47
    JNZ r1, tdd_x
    LI r1, 0
    ST r1, r0, TD_P
tdd_p:
    CALL td_cand
    LD r1, r0, TD_P
    ADDI r1, 1
    ST r1, r0, TD_P
    SLTI r1, 12
    JNZ r1, tdd_p
    LD r1, r0, TD_O
    ADDI r1, 1
    ST r1, r0, TD_O
    LD r2, r0, TD_NO
    SLT r1, r2
    JNZ r1, tdd_o
    LD r1, r0, TD_S
    ADDI r1, 1
    ST r1, r0, TD_S
    LD r2, r0, TD_N
    SLT r1, r2
    JNZ r1, tdd_s
tdd_x:
    POP lr
    RET
tdd_y0:
    LD r2, r0, TD_N
    ADD r1, r2
    ADDI r1, 4
    LD r1, r1, 0
    ST r1, r0, TD_Y0
    LI r1, 0
    ST r1, r0, TD_PP
tdp_p:
    LI r1, 0
    ST r1, r0, TD_I
tdp_i:
    CALL tk_reloj               ; tk47
    JNZ r1, tdp_sin
    LI r1, 0
    ST r1, r0, TD_J
tdp_j:
    LD r2, r0, TD_I
    MULI r2, 20
    LD r2, r2, TDT
    LD r3, r0, TD_J
    MULI r3, 20
    LD r3, r3, TDT
    LD r1, r0, TD_PP
    CALL td_alu
    LD r2, r0, TD_Y0
    SUB r1, r2
    JNZ r1, tdp_nx
    CALL td_full
    JNZ r1, tdp_nx
    CALL td_instalar
    JNZ r1, tdp_nx
    LI r1, 0
    POP lr
    RET
tdp_nx:
    LD r1, r0, TD_J
    ADDI r1, 1
    ST r1, r0, TD_J
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tdp_j
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tdp_i
    LD r1, r0, TD_PP
    ADDI r1, 1
    ST r1, r0, TD_PP
    SLTI r1, 12
    JNZ r1, tdp_p
    LD r1, r0, TD_N
    SEQI r1, 1
    JZ r1, tdp_nc
    CALL td_cond1               ; con una sola entrada: si (condición) A sino B
    JZ r1, tdp_ok
tdp_nc:
    CALL td_deep                ; cadena de 3 pasos con tablas y descarte de resultados repetidos
    JZ r1, tdp_ok
    LD r2, r0, TD_N
    SEQI r2, 1
    JZ r2, tdm_0
    CALL td_cond2               ; una entrada: si (condición) E1 sino E2, con E = constante o cadena de hasta 2 pasos
tdm_0:                          ; tk48: si nada salio, y = max/min de dos pasos simples (solo con constantes 0..15)
    JZ r1, tdp_ok
    CALL td_maxmin
tdp_ok:
    POP lr
    RET
tdp_sin:                        ; tk47: sin tiempo
    LI r1, 1
    POP lr
    RET


td_match:                       ; ¿el candidato TD_IA da la salida en todos los ejemplos donde la condición vale r2 (1/0)? -> r1 = 0 si sí
    PUSH lr
    ST r2, r0, TD_A
    LI r1, 0
    ST r1, r0, TD_K
tm_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tm_ok
    LD r1, r0, TD_K
    LD r2, r1, TDF
    LD r3, r0, TD_A
    SUB r2, r3
    JNZ r2, tm_n
    LD r2, r0, TD_IA
    MULI r2, 20
    ADD r2, r1
    LD r2, r2, TDT
    ST r2, r0, TD_Y0            ; (td_ex pisa r2)
    LD r1, r0, TD_K
    CALL td_ex
    LD r3, r0, TD_N
    ADD r1, r3
    LD r1, r1, 0
    LD r2, r0, TD_Y0
    SUB r1, r2
    JNZ r1, tm_no
tm_n:
    LD r1, r0, TD_K
    ADDI r1, 1
    ST r1, r0, TD_K
    JMP tm_k
tm_ok:
    LI r1, 0
    POP lr
    RET
tm_no:
    LI r1, 1
    POP lr
    RET

td_emit_opt:                    ; r1 = descriptor -> emite  r4 = a OP (a | constante)
    PUSH lr
    ST r1, r0, TD_A
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r5, r0, TD_A
    SHRI r5, 2
    ANDI r5, 31
    JZ r5, teo_a
    ADDI r5, -1                 ; constante = operando - 1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    MOV r4, r5
    CALL emit_i
    LD r5, r0, TD_A
    SHRI r5, 7
    LD r1, r5, ALUOPS
    LI r2, 4
    LI r3, 2
    LI r4, 0
    CALL emit_i
    POP lr
    RET
teo_a:
    LD r5, r0, TD_A
    SHRI r5, 7
    LD r1, r5, ALUOPS
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    POP lr
    RET

td_inst_cond:                   ; instala  si (cond) A sino B  en el slot 0 y lo comprueba -> r1 = 0 si vale
    PUSH lr
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r5, r0, TD_C
    JZ r5, tic_p
    MOV r6, r5
    SLTI r6, 17
    JZ r6, tic_e
    LI r1, OP_SLTI              ; a < k
    LI r2, 3
    LI r3, 0
    MOV r4, r5
    CALL emit_i
    JMP tic_x
tic_e:
    ADDI r5, -17
    LI r1, OP_SEQI              ; a == k
    LI r2, 3
    LI r3, 0
    MOV r4, r5
    CALL emit_i
    JMP tic_x
tic_p:
    LI r1, OP_ANDI              ; impar
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
tic_x:
    LD r1, r0, TD_OR
    JZ r1, tic_b
    LI r1, OP_XORI
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
tic_b:
    LD r1, r0, TD_J             ; B (condición falsa)
    LD r1, r1, TDD
    CALL td_emit_opt
    LD r1, r0, TD_I
    LD r1, r1, TDD
    SHRI r1, 2
    ANDI r1, 31
    SEQI r1, 0
    LI r4, 3
    SUB r4, r1                  ; largo de A: 2 palabras si usa a, 3 si usa una constante
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LD r1, r0, TD_I             ; A (condición verdadera)
    LD r1, r1, TDD
    CALL td_emit_opt
    LI r1, OP_ST
    LI r2, 4
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, tic_no
    LI r2, 0
    CALL td_put5
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, tic_no
    CALL validar_prueba
    JNZ r1, tic_no
    CALL td_gap                 ; tk31: ¿el umbral queda ambiguo entre dos ejemplos? -> sugerencia
    LI r1, 0
    POP lr
    RET
tic_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

td_put5:                        ; r2 = slot: copia PRO_W (PRO_N palabras) y lo activa
    PUSH lr
    ST r2, r0, TD_A
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r1, PRO_W
    LD r3, r0, PRO_N
    CALL copiar
    LD r2, r0, TD_A
    LI r1, 1
    ST r1, r2, P_EST
    LD r1, r0, PRO_N
    ST r1, r2, P_NC
    POP lr
    RET

td_cond1:                       ; entradas = 1: busca  si (condición) A sino B  con A y B pasos simples; -> r1 = 0 si instaló
    PUSH lr
    LI r1, 0
    ST r1, r0, TD_C
tcc_c:
    CALL tk_reloj               ; tk47
    JNZ r1, tcc_sin
    LI r1, 0
    ST r1, r0, TD_OR
tcc_o:
    LI r1, 0
    ST r1, r0, TD_K
    ST r1, r0, TD_BV
tcf_k:
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r1, 0                ; x = la entrada
    LD r3, r0, TD_C
    JZ r3, tcf_p
    MOV r4, r3
    SLTI r4, 17
    JZ r4, tcf_e
    MOV r5, r2
    SLT r5, r3                  ; x < k
    JMP tcf_s
tcf_e:
    ADDI r3, -17
    MOV r5, r2
    SEQ r5, r3                  ; x == k
    JMP tcf_s
tcf_p:
    MOV r5, r2
    ANDI r5, 1                  ; impar
tcf_s:
    LD r6, r0, TD_OR
    XOR r5, r6
    LD r1, r0, TD_K
    ST r5, r1, TDF
    LD r2, r0, TD_BV
    ADD r2, r5
    ST r2, r0, TD_BV
    ADDI r1, 1
    ST r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, tcf_k
    LD r1, r0, TD_BV
    JZ r1, tcc_nx               ; la condición nunca vale 1 (o siempre): no separa nada
    LD r2, r0, TD_NT
    SUB r1, r2
    JZ r1, tcc_nx
    LI r1, 0
    ST r1, r0, TD_I
tca_l:                          ; A: algún candidato que acierta donde la condición vale 1
    LD r1, r0, TD_I
    ST r1, r0, TD_IA
    LI r2, 1
    CALL td_match
    JZ r1, tcb_i
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tca_l
    JMP tcc_nx
tcb_i:
    LI r1, 0
    ST r1, r0, TD_J
tcb_l:                          ; B: algún candidato que acierta donde la condición vale 0
    LD r1, r0, TD_J
    ST r1, r0, TD_IA
    LI r2, 0
    CALL td_match
    JZ r1, tcc_go
    LD r1, r0, TD_J
    ADDI r1, 1
    ST r1, r0, TD_J
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tcb_l
    JMP tcc_nx
tcc_go:
    CALL td_inst_cond
    JNZ r1, tcc_nx
    LI r1, 0
    POP lr
    RET
tcc_nx:
    LD r1, r0, TD_OR
    ADDI r1, 1
    ST r1, r0, TD_OR
    SLTI r1, 2
    JNZ r1, tcc_o
    LD r1, r0, TD_C
    ADDI r1, 1
    ST r1, r0, TD_C
    SLTI r1, 33
    JNZ r1, tcc_c
tcc_sin:
    LI r1, 1
    POP lr
    RET


td_fp:                          ; r1 = dirección de un vector -> r1 = huella (distinta de 0)
    MOV r4, r1
    LI r1, 7
    LI r5, 0
tfp_l:
    LD r6, r0, TD_NT
    MOV r7, r5
    SLT r7, r6
    JZ r7, tfp_e
    MULI r1, 31
    MOV r6, r4
    ADD r6, r5
    LD r6, r6, 0
    ADD r1, r6
    ADDI r5, 1
    JMP tfp_l
tfp_e:
    ORI r1, 1
    RET

td_setadd:                      ; r1 = huella -> r1 = 1 si ya estaba, 0 si era nueva (y la anota)
    ST r1, r0, TD_A
    ANDI r1, 8191
tsa_p:
    LD r2, r1, TDS
    JZ r2, tsa_n
    LD r3, r0, TD_A
    SUB r2, r3
    JZ r2, tsa_d
    ADDI r1, 1
    ANDI r1, 8191
    JMP tsa_p
tsa_n:
    LD r2, r0, TD_NS
    MOV r3, r2
    SLTI r3, 6000
    JZ r3, tsa_r                ; conjunto lleno: se sigue sin anotar
    LD r3, r0, TD_A
    ST r3, r1, TDS
    ADDI r2, 1
    ST r2, r0, TD_NS
tsa_r:
    LI r1, 0
    RET
tsa_d:
    LI r1, 1
    RET

td_code:                        ; r1 = operando (canal < nin, constante, NO = c6, NO+1 = c7) -> r1 = código de cand_cadena
    LD r2, r0, TD_N
    MOV r3, r1
    SLT r3, r2
    JNZ r3, tcd_r
    LD r4, r0, TD_NO
    MOV r3, r1
    SEQ r3, r4
    JZ r3, tcd_n6
    LI r1, 6                    ; c6 (resultado del primer paso)
    RET
tcd_n6:
    MOV r3, r1
    SUB r3, r4
    SEQI r3, 1
    JZ r3, tcd_k
    LI r1, 23                   ; c7 (valor actual)
    RET
tcd_k:
    SUB r1, r2
    ADDI r1, 7
tcd_r:
    RET

td_cp1:                         ; fila NO de TDO = vector del paso 1 (candidato TD_I)  (el operando "c6")
    LD r1, r0, TD_NO
    MULI r1, 20
    LD r2, r0, TD_I
    MULI r2, 20
    LD r3, r0, TD_NT
tc1_l:
    ADDI r3, -1
    MOV r4, r2
    ADD r4, r3
    LD r4, r4, TDT
    MOV r5, r1
    ADD r5, r3
    ST r4, r5, TDO
    JNZ r3, tc1_l
    RET

td_cp2:                         ; fila NO+1 de TDO = TDW  (el operando "c7" del tercer paso)
    LD r1, r0, TD_NO
    ADDI r1, 1
    MULI r1, 20
    LD r3, r0, TD_NT
tc2_l:
    ADDI r3, -1
    LD r4, r3, TDW
    MOV r5, r1
    ADD r5, r3
    ST r4, r5, TDO
    JNZ r3, tc2_l
    RET

td_deep_prep:                   ; tabla de operandos, conjunto de huellas con los pasos de 1 operación
    PUSH lr
    LI r1, 0
    ST r1, r0, TD_O2
tdr_o:
    LI r1, 0
    ST r1, r0, TD_K
tdr_k:
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_O2
    LD r3, r0, TD_N
    MOV r4, r2
    SLT r4, r3
    JZ r4, tdr_c
    ADD r1, r2
    LD r5, r1, 0                ; canal: la entrada de ese ejemplo
    JMP tdr_s
tdr_c:
    MOV r5, r2
    SUB r5, r3                  ; constante
tdr_s:
    LD r2, r0, TD_O2
    MULI r2, 20
    LD r3, r0, TD_K
    ADD r2, r3
    ST r5, r2, TDO
    ADDI r3, 1
    ST r3, r0, TD_K
    LD r4, r0, TD_NT
    SLT r3, r4
    JNZ r3, tdr_k
    LD r1, r0, TD_O2
    ADDI r1, 1
    ST r1, r0, TD_O2
    LD r2, r0, TD_NO
    SLT r1, r2
    JNZ r1, tdr_o
    LI r1, 0
    LI r2, 8192
tdr_z:
    ADDI r2, -1
    ST r1, r2, TDS
    JNZ r2, tdr_z
    ST r1, r0, TD_NS
    LD r1, r0, TD_B
    LD r2, r0, TD_N
    ADD r1, r2
    ADDI r1, 4
    LD r1, r1, 0
    ST r1, r0, TD_Y0
    LI r1, 0
    ST r1, r0, TD_I
tdr_f:
    LD r1, r0, TD_I
    MULI r1, 20
    ADDI r1, TDT
    CALL td_fp
    CALL td_setadd
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tdr_f
    POP lr
    RET

td_v2:                          ; TDW = paso 1 (candidato TD_I) seguido de  c7 OP2 operando  -> r1 = huella
    PUSH lr
    LI r1, 0
    ST r1, r0, TD_K
tv2_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tv2_e
    LD r1, r0, TD_K
    LD r2, r0, TD_I
    MULI r2, 20
    ADD r2, r1
    LD r2, r2, TDT
    LD r3, r0, TD_O2
    MULI r3, 20
    ADD r3, r1
    LD r3, r3, TDO
    LD r1, r0, TD_P2
    CALL td_alu
    LD r2, r0, TD_K
    ST r1, r2, TDW
    ADDI r2, 1
    ST r2, r0, TD_K
    JMP tv2_k
tv2_e:
    LI r1, TDW
    CALL td_fp
    POP lr
    RET

td_eqt:                         ; ¿TDW == salida esperada en todos los ejemplos? -> r1 = 0 si sí
    PUSH lr
    LI r1, 0
    ST r1, r0, TD_K
teq_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, teq_ok
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 0
    LD r3, r0, TD_K
    LD r2, r3, TDW
    SUB r1, r2
    JNZ r1, teq_no
    ADDI r3, 1
    ST r3, r0, TD_K
    JMP teq_k
teq_ok:
    LI r1, 0
    POP lr
    RET
teq_no:
    LI r1, 1
    POP lr
    RET

td_f3:                          ; ¿(TDW OP3 operando3) == salida en los ejemplos 1.. ? -> r1 = 0 si sí
    PUSH lr
    LI r1, 1
    ST r1, r0, TD_K
tf3_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tf3_ok
    LD r4, r0, TD_K
    LD r2, r4, TDW
    LD r3, r0, TD_O3
    MULI r3, 20
    ADD r3, r4
    LD r3, r3, TDO
    LD r1, r0, TD_P3
    CALL td_alu
    ST r1, r0, TD_A
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 0
    LD r2, r0, TD_A
    SUB r1, r2
    JNZ r1, tf3_no
    LD r1, r0, TD_K
    ADDI r1, 1
    ST r1, r0, TD_K
    JMP tf3_k
tf3_ok:
    LI r1, 0
    POP lr
    RET
tf3_no:
    LI r1, 1
    POP lr
    RET

td_inst_deep:                   ; instala paso1 ; c7 OP2 x [; c7 OP3 y] y lo comprueba -> r1 = 0 si vale
    PUSH lr
    CALL td_limpiar
    LD r1, r0, TD_I
    LD r1, r1, TDD
    LI r2, 0
    LI r3, 1                    ; el primer paso va a c6
    CALL td_slot
    LD r1, r0, TD_O2
    CALL td_code
    SHLI r1, 2
    LD r2, r0, TD_P2
    SHLI r2, 7
    OR r1, r2
    LI r2, 1
    LI r3, 7                    ; el segundo paso lee c6
    CALL td_slot2
    LD r1, r0, TD_DP
    SEQI r1, 3
    JZ r1, tid_c
    LD r1, r0, TD_O3
    CALL td_code
    SHLI r1, 2
    LD r2, r0, TD_P3
    SHLI r2, 7
    OR r1, r2
    LI r2, 2
    LI r3, 0                    ; el tercer paso lee c7
    CALL td_slot2
tid_c:
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, tid_no
    CALL validar_prueba
    JNZ r1, tid_no
    LI r1, 0
    POP lr
    RET
tid_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

td_deep:                        ; cadena de 2 o 3 pasos: paso 1 (tabla) ; c7 OP2 x ; c7 OP3 y  -> r1 = 0 si instaló
    PUSH lr
    LD r1, r0, TK_KM
    JZ r1, tdq_go
    LD r1, r0, TD_N
    SEQI r1, 3
    JZ r1, tdq_go
    LI r1, 1                    ; 3 entradas con constantes 0..15: demasiado caro
    POP lr
    RET
tdq_go:
    CALL td_deep_prep
    LI r1, 0
    ST r1, r0, TD_I
tdq_i:
    CALL tk_reloj               ; tk47
    JNZ r1, tdq_sin
    CALL td_cp1
    LI r1, 0
    ST r1, r0, TD_O2
tdq_o:
    LI r1, 0
    ST r1, r0, TD_P2
tdq_p:
    CALL td_v2
    CALL td_setadd
    JNZ r1, tdq_nx              ; este resultado ya se vio: no se repite
    CALL td_eqt
    JNZ r1, tdq_3
    LI r1, 2
    ST r1, r0, TD_DP
    CALL td_inst_deep
    JNZ r1, tdq_3
    POP lr
    RET                         ; r1 = 0
tdq_3:
    CALL td_cp2
    LI r1, 0
    ST r1, r0, TD_O3
tdq_o3:
    LI r1, 0
    ST r1, r0, TD_P3
tdq_p3:
    LD r2, r0, TDW
    LD r3, r0, TD_O3
    MULI r3, 20
    LD r3, r3, TDO
    LD r1, r0, TD_P3
    CALL td_alu
    LD r2, r0, TD_Y0
    SUB r1, r2
    JNZ r1, tdq_n3
    CALL td_f3
    JNZ r1, tdq_n3
    LI r1, 3
    ST r1, r0, TD_DP
    CALL td_inst_deep
    JNZ r1, tdq_n3
    POP lr
    RET                         ; r1 = 0
tdq_n3:
    LD r1, r0, TD_P3
    ADDI r1, 1
    ST r1, r0, TD_P3
    SLTI r1, 12
    JNZ r1, tdq_p3
    LD r1, r0, TD_O3
    ADDI r1, 1
    ST r1, r0, TD_O3
    LD r2, r0, TD_NO
    ADDI r2, 2
    SLT r1, r2
    JNZ r1, tdq_o3
tdq_nx:
    LD r1, r0, TD_P2
    ADDI r1, 1
    ST r1, r0, TD_P2
    SLTI r1, 12
    JNZ r1, tdq_p
    LD r1, r0, TD_O2
    ADDI r1, 1
    ST r1, r0, TD_O2
    LD r2, r0, TD_NO
    ADDI r2, 1
    SLT r1, r2
    JNZ r1, tdq_o
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tdq_i
tdq_sin:
    LI r1, 1
    POP lr
    RET


TD_IMM:     .word OP_ADDI, OP_ADDI, OP_MULI, OP_XORI, OP_ANDI, OP_ORI, OP_SHLI, OP_SHRI, OP_MODI, OP_DIVI, OP_SLTI, OP_SEQI

td_flags:                       ; vector 0/1 de la condición TD_ID en los ejemplos (0 = impar, 1..16 = a<k, 17..32 = a==k-17, x2 invertida)
    PUSH lr
    LD r1, r0, TD_ID
    MOV r2, r1
    MODI r2, 33
    ST r2, r0, TD_C
    DIVI r1, 33
    ST r1, r0, TD_OR
    LI r1, 0
    ST r1, r0, TD_K
    ST r1, r0, TD_BV
tfl_k:
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r1, 0
    LD r3, r0, TD_C
    JZ r3, tfl_p
    MOV r4, r3
    SLTI r4, 17
    JZ r4, tfl_e
    MOV r5, r2
    SLT r5, r3
    JMP tfl_s
tfl_e:
    ADDI r3, -17
    MOV r5, r2
    SEQ r5, r3
    JMP tfl_s
tfl_p:
    MOV r5, r2
    ANDI r5, 1
tfl_s:
    LD r6, r0, TD_OR
    XOR r5, r6
    LD r1, r0, TD_K
    LD r2, r0, TD_ID
    MULI r2, 20
    ADD r2, r1
    ST r5, r2, TDG
    LD r2, r0, TD_BV
    ADD r2, r5
    ST r2, r0, TD_BV
    ADDI r1, 1
    ST r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, tfl_k
    LD r1, r0, TD_BV
    JZ r1, tfl_nv
    LD r2, r0, TD_NT
    SUB r1, r2
    JZ r1, tfl_nv
    LI r1, 1
    JMP tfl_w
tfl_nv:
    LI r1, 0
tfl_w:
    LD r2, r0, TD_ID
    ST r1, r2, TDVL
    POP lr
    RET

td_cmp:                         ; r2 = 0/1: ¿TDW acierta la salida en todos los ejemplos donde la condición TD_Q vale r2? -> r1 = 0 si sí
    ST r2, r0, TD_A
    LD r1, r0, TD_Q
    MULI r1, 20
    ST r1, r0, TD_BV
    LI r1, 0
    ST r1, r0, TD_K
tcm_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tcm_ok
    LD r3, r0, TD_K
    LD r1, r0, TD_BV
    ADD r1, r3
    LD r1, r1, TDG
    LD r2, r0, TD_A
    SUB r1, r2
    JNZ r1, tcm_n
    LD r1, r3, TDW
    LD r2, r3, TDY
    SUB r1, r2
    JNZ r1, tcm_no
tcm_n:
    ADDI r3, 1
    ST r3, r0, TD_K
    JMP tcm_k
tcm_ok:
    LI r1, 0
    RET
tcm_no:
    LI r1, 1
    RET

td_vis:                         ; prueba el vector TDW (descriptor TD_DS) como rama de cada condición; TD_FD = condición+1 cuando ya hay las dos ramas
    LI r1, 0
    ST r1, r0, TD_Q
tvs_c:
    LD r1, r0, TD_Q
    LD r2, r1, TDVL
    JZ r2, tvs_n
    LD r2, r1, TDAA
    JNZ r2, tvs_b
    LI r2, 1
    PUSH lr
    CALL td_cmp
    POP lr
    JNZ r1, tvs_b
    LD r1, r0, TD_Q
    LD r2, r0, TD_DS
    ST r2, r1, TDAA
tvs_b:
    LD r1, r0, TD_Q
    LD r2, r1, TDBB
    JNZ r2, tvs_k
    LI r2, 0
    PUSH lr
    CALL td_cmp
    POP lr
    JNZ r1, tvs_k
    LD r1, r0, TD_Q
    LD r2, r0, TD_DS
    ST r2, r1, TDBB
tvs_k:
    LD r1, r0, TD_Q
    LD r2, r1, TDAA
    JZ r2, tvs_n
    LD r2, r1, TDBB
    JZ r2, tvs_n
    ADDI r1, 1
    ST r1, r0, TD_FD
    RET
tvs_n:
    LD r1, r0, TD_Q
    ADDI r1, 1
    ST r1, r0, TD_Q
    SLTI r1, 66
    JNZ r1, tvs_c
    RET

td_step_emit:                   ; r1 = operando (0 = a, k+1 = constante k), r2 = operación -> emite  r4 = r4 OP (a | k)
    PUSH lr
    ST r2, r0, TD_A
    JZ r1, tse_r
    ADDI r1, -1
    MOV r4, r1
    LD r2, r0, TD_A
    SEQI r2, 1
    JZ r2, tse_i
    LI r3, 0
    SUB r3, r4
    MOV r4, r3                  ; restar k = sumar -k
tse_i:
    LD r2, r0, TD_A
    LD r1, r2, TD_IMM
    LI r2, 4
    LI r3, 0
    CALL emit_i
    POP lr
    RET
tse_r:
    LD r2, r0, TD_A
    LD r1, r2, ALUOPS
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    POP lr
    RET

td_expr_emit:                   ; r1 = descriptor (1 = constante, 2 = un paso, 3 = dos pasos) -> emite r4 = expresión
    PUSH lr
    ST r1, r0, TD_DS
    ANDI r1, 3
    SEQI r1, 1
    JZ r1, tee_s
    LD r4, r0, TD_DS
    SHRI r4, 2
    ANDI r4, 65535              ; tk46: constantes de 16 bits (las deducidas de los datos)
    LI r1, OP_LI
    LI r2, 4
    LI r3, 0
    CALL emit_i
    POP lr
    RET
tee_s:
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r5, r0, TD_DS
    SHRI r5, 2
    ANDI r5, 255
    LD r5, r5, TDD
    MOV r1, r5
    SHRI r1, 2
    ANDI r1, 31
    SHRI r5, 7
    MOV r2, r5
    CALL td_step_emit
    LD r1, r0, TD_DS
    ANDI r1, 3
    SEQI r1, 3
    JZ r1, tee_f
    LD r1, r0, TD_DS
    SHRI r1, 15
    ANDI r1, 15
    MOV r2, r1
    LD r1, r0, TD_DS
    SHRI r1, 10
    ANDI r1, 31
    CALL td_step_emit
tee_f:
    POP lr
    RET

td_inst_c2:                     ; instala  si (condición TD_FD-1) E1 sino E2  y lo comprueba -> r1 = 0 si vale
    PUSH lr
    LD r1, r0, TD_FD
    ADDI r1, -1
    ST r1, r0, TD_ID
    MOV r2, r1
    MODI r2, 33
    ST r2, r0, TD_C
    DIVI r1, 33
    ST r1, r0, TD_OR
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r5, r0, TD_C
    JZ r5, tc2_p
    MOV r6, r5
    SLTI r6, 17
    JZ r6, tc2_e
    LI r1, OP_SLTI
    LI r2, 3
    LI r3, 0
    MOV r4, r5
    CALL emit_i
    JMP tc2_x
tc2_e:
    ADDI r5, -17
    LI r1, OP_SEQI
    LI r2, 3
    LI r3, 0
    MOV r4, r5
    CALL emit_i
    JMP tc2_x
tc2_p:
    LI r1, OP_ANDI
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
tc2_x:
    LD r1, r0, TD_OR
    JZ r1, tc2_b
    LI r1, OP_XORI
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
tc2_b:
    LD r1, r0, TD_ID
    LD r1, r1, TDBB
    CALL td_expr_emit
    LD r1, r0, TD_ID
    LD r1, r1, TDAA
    ANDI r1, 3
    MOV r4, r1                  ; largo de la rama verdadera (1, 2 o 3 palabras)
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LD r1, r0, TD_ID
    LD r1, r1, TDAA
    CALL td_expr_emit
    LI r1, OP_ST
    LI r2, 4
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, tc2_no
    LI r2, 0
    CALL td_put5
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, tc2_no
    CALL validar_prueba
    JNZ r1, tc2_no
    CALL td_gap
    LI r1, 0
    POP lr
    RET
tc2_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

td_chk:                         ; -> r1 = 0 si ya se instaló una regla, 1 si hay que seguir
    PUSH lr
    LD r1, r0, TD_FD
    JZ r1, tck_s
    CALL td_inst_c2
    JZ r1, tck_f
    LD r2, r0, TD_FD
    ADDI r2, -1
    LI r1, 0
    ST r1, r2, TDVL             ; esta condición no sirvió: se descarta
    ST r1, r0, TD_FD
tck_s:
    LI r1, 1
tck_f:
    POP lr
    RET



; =====================================================================
;  tk30: ANALISIS DIRECTO DE CONSTANTES (sin techo de 15)
;  Una o dos entradas.  En vez de probar constantes una por una, se DEDUCE de los ejemplos:
;     y = m1*a + m2*b + c        (c = y0 - m1*a0 - m2*b0, leido del primer ejemplo)
;     y = (m1*a + m2*b + c) mod P   con P leido de max(y): P = max(y)+1 .. max(y)+8
;     y = a xor k                (k = y0 xor a0)
;  Solo se recorren los multiplicadores chicos; la constante y el modulo salen de los datos.
;  Es un ultimo recurso antes de tk_dos: lo que ya se resolvia sigue igual.
; =====================================================================
.equ DR_M1,      0x8222
.equ DR_M2,      0x8223
.equ DR_P,       0x8224
.equ DR_C,       0x8225
.equ DR_YM,      0x8226
.equ DR_K,       0x8227
.equ DR_PI,      0x8228
.equ DR_ML1,     0x8229
.equ DR_ML2,     0x822A
.equ DR_MD,      0x822B
.equ TK_HINT,    0x822C           ; 0 = nada ; X+1 = sugerencia: probar con a = X
.equ DR_SHOW,    0x822D           ; 1 = la regla instalada viene de td_dir (se muestra con su propia linea)
.equ DX0,       0xEA00
.equ DX1,       0xEA20
.equ DYY,       0xEA40

td_dir:                         ; -> r1 = 0 si instalo una regla deducida de los datos
    PUSH lr
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    LD r2, r0, TD_N
    SLTI r2, 3
    JZ r2, dr_no
    LD r2, r0, TD_NT
    SLTI r2, 5
    JNZ r2, dr_no
    LI r1, 0
    ST r1, r0, DR_K
    ST r1, r0, DR_YM
dr_cp:
    LD r1, r0, DR_K
    CALL td_ex
    LD r2, r1, 0
    LD r3, r0, DR_K
    ST r2, r3, DX0
    LI r5, 0
    LD r4, r0, TD_N
    SEQI r4, 2
    JZ r4, dr_c1
    LD r5, r1, 1
dr_c1:
    ST r5, r3, DX1
    LD r4, r0, TD_N
    ADD r4, r1
    LD r4, r4, 0
    ST r4, r3, DYY
    LD r6, r0, DR_YM
    SLT r6, r4
    JZ r6, dr_nm
    ST r4, r0, DR_YM
dr_nm:
    ADDI r3, 1
    ST r3, r0, DR_K
    LD r2, r0, TD_NT
    SLT r3, r2
    JNZ r3, dr_cp
    LI r1, 64                   ; multiplicadores: 1 entrada 1..1023 ; 2 entradas 0..63 cada uno
    LI r2, 64
    LD r3, r0, TD_N
    SEQI r3, 1
    JZ r3, dr_l
    LI r1, 1024
    LI r2, 1
dr_l:
    ST r1, r0, DR_ML1
    ST r2, r0, DR_ML2
    LI r1, 0
    ST r1, r0, DR_MD
    LD r1, r0, TD_N
    SEQI r1, 1
    JZ r1, dr_pi0
    LD r1, r0, DX0              ; a xor k
    LD r2, r0, DYY
    XOR r1, r2
    ST r1, r0, DR_C
    LI r1, 1
    ST r1, r0, DR_MD
    LI r1, 1
    ST r1, r0, DR_K
dr_xk:
    LD r1, r0, DR_K
    LD r2, r0, TD_NT
    MOV r3, r1
    SLT r3, r2
    JZ r3, dr_xh
    LD r2, r1, DX0
    LD r3, r0, DR_C
    XOR r2, r3
    LD r4, r1, DYY
    SEQ r2, r4
    JZ r2, dr_xn
    ADDI r1, 1
    ST r1, r0, DR_K
    JMP dr_xk
dr_xh:
    CALL td_inst_dir
    JZ r1, dr_ok
dr_xn:
    LI r1, 0
    ST r1, r0, DR_MD
dr_pi0:
    LI r1, 0
    ST r1, r0, DR_PI
dr_p:
    LD r1, r0, DR_PI
    JZ r1, dr_p0
    LD r2, r0, DR_YM
    ADD r1, r2
dr_p0:
    ST r1, r0, DR_P
    LD r1, r0, DR_PI
    LD r3, r0, DR_YM
    OR r1, r3                   ; si P = 1 (todo 0) no hay nada que deducir
    JZ r1, dr_pn
    LI r1, 0
    ST r1, r0, DR_M1
dr_m1:
    LI r1, 0
    ST r1, r0, DR_M2
dr_m2:
    LD r1, r0, DR_M1
    LD r2, r0, DR_M2
    OR r1, r2
    JZ r1, dr_nx               ; m1 = m2 = 0: constante, no
    LD r1, r0, DR_M1
    LD r2, r0, DX0
    MUL r1, r2
    LD r3, r0, DR_M2
    LD r4, r0, DX1
    MUL r3, r4
    ADD r1, r3                  ; r1 = m1*a0 + m2*b0
    LD r2, r0, DR_P
    LD r5, r0, DYY
    JZ r2, dr_cz
    MOD r1, r2                  ; con modulo: c = (y0 + P - t mod P) mod P
    ADD r5, r2
    SUB r5, r1
    MOD r5, r2
    JMP dr_cs
dr_cz:
    SUB r5, r1                  ; sin modulo: c = y0 - t (debe caber en 16 bits con signo)
    LI r6, 32768
    ADD r6, r5
    SHRI r6, 16
    JNZ r6, dr_nx
dr_cs:
    ST r5, r0, DR_C
    LI r1, 1
    ST r1, r0, DR_K
dr_k:
    LD r1, r0, DR_K
    LD r2, r0, TD_NT
    MOV r3, r1
    SLT r3, r2
    JZ r3, dr_hit
    LD r2, r1, DX0
    LD r3, r0, DR_M1
    MUL r2, r3
    LD r4, r1, DX1
    LD r3, r0, DR_M2
    MUL r4, r3
    ADD r2, r4
    LD r3, r0, DR_C
    ADD r2, r3
    LD r3, r0, DR_P
    JZ r3, dr_k2
    MOD r2, r3
dr_k2:
    LD r4, r1, DYY
    SEQ r2, r4
    JZ r2, dr_nx
    ADDI r1, 1
    ST r1, r0, DR_K
    JMP dr_k
dr_hit:
    CALL td_inst_dir
    JZ r1, dr_ok
dr_nx:
    LD r1, r0, DR_M2
    ADDI r1, 1
    ST r1, r0, DR_M2
    LD r2, r0, DR_ML2
    SLT r1, r2
    JNZ r1, dr_m2
    LD r1, r0, DR_M1
    ADDI r1, 1
    ST r1, r0, DR_M1
    LD r2, r0, DR_ML1
    SLT r1, r2
    JNZ r1, dr_m1
dr_pn:
    LD r1, r0, DR_PI
    ADDI r1, 1
    ST r1, r0, DR_PI
    SLTI r1, 9
    JNZ r1, dr_p
dr_no:
    LI r1, 1
    POP lr
    RET
dr_ok:
    LI r1, 0
    POP lr
    RET


.equ SG_MAX,    0xEA60
.equ SG_X,      0xEA61
.equ SG_YA,     0xEA62
.equ SG_K,      0xEA63
.equ SG_NE,     0xEA64
.equ SG_B,      0xEA65
.equ SG_T,      0xEA68
.equ SG_NH,     0xEA6E           ; sugerencias de segunda opinion ya hechas en esta sesion (maximo 2)
.equ SGA,       0xEB00           ; copia de la regla hallada (160 palabras)
.equ SGB,       0xEBA0           ; copia de la regla competidora

tk_segunda:                     ; con 1 entrada y regla hallada con constantes 0..3: busca otra con 0..15 y, si difieren, sugiere donde
    LD r1, r0, SG_NH
    SLTI r1, 2
    JNZ r1, sg_go               ; ya se hicieron 2 sugerencias en esta sesion: no se insiste
    RET
sg_go:
    LI r1, 0                    ; con una regla de un solo modulo (c0 ADD c0, c0 MUL 3...) no se pone en duda: es lo mas simple que hay
    LI r2, NSLOT
sg_n:
    ADDI r2, -1
    LD r3, r2, P_EST
    JZ r3, sg_n1
    ADDI r1, 1
sg_n1:
    JNZ r2, sg_n
    SLTI r1, 2
    JZ r1, sg_go2
    RET
sg_go2:
    PUSH lr
    CALL base_mision
    ST r1, r0, SG_B
    LD r2, r1, 2
    LD r3, r1, 3
    ADD r2, r3
    ST r2, r0, SG_NE
    LI r2, 0
    ST r2, r0, SG_MAX
    ST r2, r0, SG_K
sg_m:
    LD r1, r0, SG_K
    LD r2, r0, SG_NE
    MOV r3, r1
    SLT r3, r2
    JZ r3, sg_m2
    MULI r1, 2
    LD r2, r0, SG_B
    ADD r1, r2
    LD r1, r1, 4
    LD r2, r0, SG_MAX
    MOV r3, r2
    SLT r3, r1
    JZ r3, sg_mn
    ST r1, r0, SG_MAX
sg_mn:
    LD r1, r0, SG_K
    ADDI r1, 1
    ST r1, r0, SG_K
    JMP sg_m
sg_m2:
    LI r1, P_EST
    LI r2, SGA
    LI r3, 160
    CALL copiar
    LI r1, 0
    ST r1, r0, SG_T
sg_s:                           ; intento SG_T: 0 = busqueda voraz con constantes 0..15 ; 1 = condicional si a<k: E1 sino E2
    LI r1, 1
    ST r1, r0, TK_KM
    LI r2, 0
    LI r3, NSLOT
sg_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, sg_c
    LI r3, 160
sg_g:
    ADDI r3, -1
    ST r2, r3, BESTG
    JNZ r3, sg_g
    LD r1, r0, SG_T
    JNZ r1, sg_cd
    CALL voraz_multi
    CALL evaluar
    JNZ r1, sg_nx
    CALL validar_prueba
    JNZ r1, sg_nx
    CALL podar
    JMP sg_f
sg_cd:
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    CALL td_build               ; la tabla de candidatos se arma aqui (no depende de que tk_dos haya corrido)
    CALL td_cond2
    JNZ r1, sg_nx
    LI r1, 0
    ST r1, r0, TK_HINT          ; la sugerencia es sobre la regla A, no sobre la competidora
sg_f:
    LI r1, P_EST
    LI r2, SGB
    LI r3, 160
    CALL copiar
    LD r1, r0, SG_MAX
    ADDI r1, 4
    MOV r2, r1
    SLTI r2, 60000
    JNZ r2, sg_xo
    LI r1, 59999                ; el teclado no acepta mas de 59999
sg_xo:
    ST r1, r0, SG_X
sg_x:
    LI r1, SGA
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    CALL sg_run
    ST r1, r0, SG_YA
    LI r1, SGB
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    CALL sg_run
    LD r2, r0, SG_YA
    SUB r1, r2
    JNZ r1, sg_d
    LD r1, r0, SG_X
    JZ r1, sg_nx
    ADDI r1, -1
    ST r1, r0, SG_X
    JMP sg_x
sg_nx:                          ; esta competidora no existe o es equivalente: se prueba la siguiente
    LD r1, r0, SG_T
    ADDI r1, 1
    ST r1, r0, SG_T
    SLTI r1, 2
    JNZ r1, sg_s
    JMP sg_r
sg_d:
    LD r1, r0, SG_X
    ADDI r1, 1
    ST r1, r0, TK_HINT
    LD r1, r0, SG_NH
    ADDI r1, 1
    ST r1, r0, SG_NH
sg_r:
    LI r1, SGA
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LI r1, 0
    ST r1, r0, TK_KM
    POP lr
    RET
sg_run:                         ; corre la regla instalada con a = SG_X -> r1 = resultado
    PUSH lr
    LI r2, 0
    LI r4, 8
sg_z:
    ST r2, r4, CH-1
    ADDI r4, -1
    JNZ r4, sg_z
    LD r4, r0, SG_X
    ST r4, r0, CH
    CALL correr_cadena
    LD r1, r0, CH+7
    POP lr
    RET

td_gap:                         ; condicion a<k (TD_C = 1..16) con 1 entrada: si entre el mayor a que cumple y el menor que no
                                ; hay hueco, el umbral podria estar en varios sitios -> TK_HINT = (lo+hi)/2 + 1
    PUSH lr
    LD r1, r0, TD_N
    SEQI r1, 1
    JZ r1, tg_f
    LD r1, r0, TD_C
    JZ r1, tg_f
    SLTI r1, 17
    JZ r1, tg_f
    LI r1, 0
    ST r1, r0, DR_K             ; j
    ST r1, r0, DR_M1            ; hay lo
    ST r1, r0, DR_M2            ; hay hi
    ST r1, r0, DR_C             ; lo
    ST r1, r0, DR_P             ; hi
tg_l:
    LD r1, r0, DR_K
    CALL td_ex
    LD r2, r1, 0                ; a del ejemplo j
    LD r3, r0, TD_C
    MOV r4, r2
    SLT r4, r3                  ; a < k ?
    JZ r4, tg_h
    LD r5, r0, DR_M1
    JZ r5, tg_sl
    LD r5, r0, DR_C
    SLT r5, r2                  ; lo < a ?
    JZ r5, tg_n
tg_sl:
    ST r2, r0, DR_C
    LI r5, 1
    ST r5, r0, DR_M1
    JMP tg_n
tg_h:
    LD r5, r0, DR_M2
    JZ r5, tg_sh
    LD r5, r0, DR_P
    MOV r6, r2
    SLT r6, r5                  ; a < hi ?
    JZ r6, tg_n
tg_sh:
    ST r2, r0, DR_P
    LI r5, 1
    ST r5, r0, DR_M2
tg_n:
    LD r1, r0, DR_K
    ADDI r1, 1
    ST r1, r0, DR_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, tg_l
    LD r1, r0, DR_M1
    LD r2, r0, DR_M2
    AND r1, r2
    JZ r1, tg_f
    LD r1, r0, DR_P
    LD r2, r0, DR_C
    SUB r1, r2                  ; hi - lo
    SLTI r1, 2
    JNZ r1, tg_f                ; vecinos: no hay hueco
    LD r1, r0, DR_P
    ADD r1, r2
    SHRI r1, 1
    ADDI r1, 1
    ST r1, r0, TK_HINT
tg_f:
    POP lr
    RET

td_per:                         ; tk41: 1 entrada; busca el k mas chico (2..8, 2k <= ejemplos) tal que todas las clases a mod k
    PUSH lr                     ; aparecen, cada una con >= 2 ejemplos y la misma salida; instala la tabla empaquetada -> r1 = 0
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    LD r2, r0, TD_N
    SEQI r2, 1
    JZ r2, tp_no
    LI r1, 1
    ST r1, r0, PER_K
tp_k:
    LD r1, r0, PER_K
    ADDI r1, 1
    ST r1, r0, PER_K
    MOV r2, r1
    SLTI r2, 9
    JZ r2, tp_no
    SHLI r1, 1                  ; 2k <= ejemplos de entrenamiento
    LD r2, r0, TD_NT
    ADDI r2, 1
    SLT r1, r2
    JZ r1, tp_no
    LI r1, 65535                ; tk42: menor entrada de los ejemplos
    ST r1, r0, PER_V
    LI r1, 8                    ; contadores a 0
tp_z:
    ADDI r1, -1
    ST r0, r1, PER_N
    JNZ r1, tp_z
    LI r1, 0
    ST r1, r0, PER_I
tp_e:                           ; recorrer los ejemplos de entrenamiento
    LD r1, r0, PER_I
    LD r2, r0, TD_NT
    MOV r3, r1
    SLT r3, r2
    JZ r3, tp_c
    CALL td_ex
    LD r3, r1, 0                ; a
    LD r6, r0, PER_V
    MOV r7, r3
    SLT r7, r6
    JZ r7, tp_mv
    ST r3, r0, PER_V
tp_mv:
    LD r4, r1, 1                ; y
    LD r5, r0, PER_K
    MOD r3, r5                  ; r3 = clase
    LD r6, r3, PER_N
    JNZ r6, tp_e2
    ST r4, r3, PER_T            ; primera vez: se anota la salida de la clase
    JMP tp_e3
tp_e2:
    LD r7, r3, PER_T
    SUB r7, r4
    JNZ r7, tp_k                ; misma clase con otra salida: este k no sirve
tp_e3:
    ADDI r6, 1
    ST r6, r3, PER_N
    LD r1, r0, PER_I
    ADDI r1, 1
    ST r1, r0, PER_I
    JMP tp_e
tp_c:                           ; tk42: r7 = clases faltantes, r8 = clases con un solo ejemplo; r5/r6 = minimo/maximo de las presentes
    LI r5, 65535
    LI r6, 0
    LI r7, 0
    LI r8, 0
    LD r1, r0, PER_K
tp_c1:
    ADDI r1, -1
    LD r2, r1, PER_N
    JNZ r2, tp_c0
    ADDI r7, 1                  ; clase faltante (se recuerda para la sugerencia)
    ST r1, r0, PER_I
    JMP tp_c3
tp_c0:
    SEQI r2, 1
    ADD r8, r2
    LD r2, r1, PER_T
    MOV r3, r2
    SLT r3, r5
    JZ r3, tp_c2
    MOV r5, r2
tp_c2:
    MOV r3, r6
    SLT r3, r2
    JZ r3, tp_c3
    MOV r6, r2
tp_c3:
    JNZ r1, tp_c1
    SUB r6, r5                  ; r6 = rango de las presentes
    JNZ r7, tp_par              ; falta alguna clase: no se instala (no se inventa)
    MOV r2, r8                  ; a lo sumo 1 clase con un solo ejemplo (la que aporta la persona al responder la sugerencia) ...
    SLTI r2, 2
    JZ r2, tp_k
    LD r2, r0, PER_K            ; ... y al menos 2 clases con >= 2 ejemplos
    SUB r2, r8
    SLTI r2, 2
    JNZ r2, tp_k
    JZ r6, tp_no                ; constante: no es una tabla (otras etapas)
    ST r5, r0, PER_M
    LI r2, 0                    ; b = bits del rango
tp_b:
    ADDI r2, 1
    MOV r3, r6
    SHR r3, r2
    JNZ r3, tp_b
    ST r2, r0, PER_B
    LD r3, r0, PER_K            ; k*b <= 32
    MUL r3, r2
    SLTI r3, 33
    JZ r3, tp_k
    LD r1, r0, PER_K            ; C = suma de (T[r] - m) << (r*b)
    LI r7, 0
tp_p:
    ADDI r1, -1
    LD r3, r1, PER_T
    SUB r3, r5
    MOV r4, r1
    MUL r4, r2
    SHL r3, r4
    OR r7, r3
    JNZ r1, tp_p
    MOV r1, r7
    SHRI r1, 16
    ST r1, r0, PER_CH
    ANDI r7, 65535
    ST r7, r0, PER_CL
    CALL tp_inst
    JNZ r1, tp_k                ; no paso la comprobacion: probar otro k
    LI r1, 0
    POP lr
    RET
tp_par:                         ; tk42: falta exactamente 1 clase, ninguna con un solo ejemplo, k >= 3, no constante ->
    SEQI r7, 1                  ; sugerencia: la menor entrada >= la menor de los ejemplos que cae en la clase que falta
    JZ r7, tp_k
    JNZ r8, tp_k
    JZ r6, tp_k
    LD r2, r0, PER_K
    SLTI r2, 3
    JNZ r2, tp_k
    LD r2, r0, PER_SUG
    JNZ r2, tp_k                ; ya hay una (de un k mas chico)
    LD r2, r0, PER_K
    LD r3, r0, PER_V            ; X = minx - (minx mod k) + c ; si X < minx, X = X + k
    MOV r4, r3
    MOD r4, r2
    SUB r3, r4
    LD r4, r0, PER_I
    ADD r3, r4
    LD r4, r0, PER_V
    MOV r5, r3
    SLT r5, r4
    JZ r5, tp_px
    ADD r3, r2
tp_px:
    MOV r5, r3                  ; el teclado no acepta mas de 59999
    SLTI r5, 60000
    JZ r5, tp_k
    ADDI r3, 1
    ST r3, r0, PER_SUG
    JMP tp_k
tp_no:
    LI r1, 1
    POP lr
    RET

tp_inst:                        ; emite LD r2,c0; MODI r2,k; MULI r2,b; LI r1,C (+SHLI/ORI); SHR r1,r2; ANDI r1,2^b-1; +m; ST; RET
    PUSH lr
    LI r1, 5
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_MODI
    LI r2, 2
    LI r3, 0
    LD r4, r0, PER_K
    CALL emit_i
    LI r1, OP_MULI
    LI r2, 2
    LI r3, 0
    LD r4, r0, PER_B
    CALL emit_i
    LD r4, r0, PER_CH
    JZ r4, tpi_l
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LI r1, OP_SHLI
    LI r2, 1
    LI r3, 0
    LI r4, 16
    CALL emit_i
    LI r1, OP_ORI
    LI r2, 1
    LI r3, 0
    LD r4, r0, PER_CL
    CALL emit_i
    JMP tpi_s
tpi_l:
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    LD r4, r0, PER_CL
    CALL emit_i
tpi_s:
    LI r1, OP_SHR
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r4, 1                    ; mascara 2^b - 1
    LD r2, r0, PER_B
    SHL r4, r2
    ADDI r4, -1
    LI r1, OP_ANDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LD r4, r0, PER_M
    JZ r4, di_f
    MOV r1, r4
    SLTI r1, 32768
    JZ r1, tpi_g
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    JMP di_f
tpi_g:                          ; base > 32767: LI r3, m ; ADD r1, r3
    LI r1, OP_LI
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LI r1, OP_ADD
    LI r2, 1
    LI r3, 3
    LI r4, 0
    CALL emit_i
    JMP di_f

dr_per:                         ; muestra: y = tabla que se repite cada k: T0, T1, ... (segun a mod k)
    PUSH lr
    LI r1, str_dr0
    CALL puts
    LI r1, str_pr1
    CALL puts
    LD r1, r0, PER_K
    CALL putn
    LI r1, str_pr2
    CALL puts
    LI r1, 0
    ST r1, r0, PER_I
dpr_l:
    LD r1, r0, PER_I
    LD r2, r0, PER_B
    MUL r1, r2                  ; T[i] = ((C >> i*b) AND (2^b - 1)) + m
    LD r3, r0, PER_CH
    SHLI r3, 16
    LD r4, r0, PER_CL
    OR r3, r4
    SHR r3, r1
    LI r4, 1
    SHL r4, r2
    ADDI r4, -1
    AND r3, r4
    LD r4, r0, PER_M
    ADD r3, r4
    MOV r1, r3
    CALL putn
    LD r1, r0, PER_I
    ADDI r1, 1
    ST r1, r0, PER_I
    LD r2, r0, PER_K
    SUB r2, r1
    JZ r2, dpr_f
    LI r1, str_pr3
    CALL puts
    JMP dpr_l
dpr_f:
    LI r1, str_pr4
    CALL puts
    LD r1, r0, PER_K
    CALL putn
    LI r1, str_pr5
    CALL puts
    CALL putnl
    POP lr
    RET

dr_imprimir:                    ; muestra la regla deducida: y = ... (usa DR_M1, DR_M2, DR_C, DR_P, DR_MD)
    LD r1, r0, DR_SHOW
    SEQI r1, 5
    JNZ r1, dr_per
    LD r1, r0, DR_SHOW
    SEQI r1, 2
    JNZ r1, dr_poly
    LD r1, r0, DR_SHOW
    SEQI r1, 4
    JNZ r1, dr_q3
    LD r1, r0, DR_SHOW
    SEQI r1, 7
    JNZ r1, dr_frac             ; tk55
    LD r1, r0, DR_SHOW
    SEQI r1, 8
    JNZ r1, dr_si               ; tk56
    LD r1, r0, DR_SHOW
    SLTI r1, 9
    JZ r1, dr_pieza             ; tk58 (9) y tk61 (10)
dp_nopoly:
    PUSH lr
    LI r1, str_dr0
    CALL puts
    LD r1, r0, DR_MD
    JZ r1, dp_a
    LI r1, str_drx
    CALL puts
    LD r1, r0, DR_C
    CALL putn
    JMP dp_z
dp_a:
    LD r1, r0, DR_P
    JZ r1, dp_b
    LI r1, str_drl
    CALL puts
dp_b:
    LD r1, r0, DR_M1
    JZ r1, dp_c
    SEQI r1, 1
    JNZ r1, dp_b1
    LD r1, r0, DR_M1
    CALL putn
    LI r1, str_drt
    CALL puts
dp_b1:
    LI r1, str_dra
    CALL puts
dp_c:
    LD r1, r0, DR_M2
    JZ r1, dp_d
    LD r2, r0, DR_M1
    JZ r2, dp_c1
    LI r1, str_drp
    CALL puts
dp_c1:
    LD r1, r0, DR_M2
    SEQI r1, 1
    JNZ r1, dp_c2
    LD r1, r0, DR_M2
    CALL putn
    LI r1, str_drt
    CALL puts
dp_c2:
    LI r1, str_drb
    CALL puts
dp_d:
    LD r1, r0, DR_C
    JZ r1, dp_e
    LD r2, r0, DR_M1
    LD r3, r0, DR_M2
    OR r2, r3
    SHRI r1, 31
    JNZ r1, dp_neg
    JZ r2, dp_pos
    LI r1, str_drp
    CALL puts
dp_pos:
    LD r1, r0, DR_C
    CALL putn
    JMP dp_e
dp_neg:
    LI r1, str_drn
    CALL puts
    LI r1, 0
    LD r2, r0, DR_C
    SUB r1, r2
    CALL putn
dp_e:
    LD r1, r0, DR_P
    JZ r1, dp_z
    LI r1, str_drr
    CALL puts
    LI r1, str_drm
    CALL puts
    LD r1, r0, DR_P
    CALL putn
dp_z:
    CALL putnl
    POP lr
    RET

str_dr0:    .str "   slot 0: deducida de los datos: y = "
str_drx:    .str "{ xor "
str_dra:    .str "{"
str_drb:    .str "|"
str_drl:    .str "("
str_drr:    .str ")"
str_drt:    .str "*"
str_drm:    .str " mod "
str_drp:    .str " + "
str_drn:    .str " - "
str_drh1:   .str "(ojo: con estos ejemplos tengo mas de una regla posible. Probame con "
str_drh2:   .str " para ver cual es la correcta.)\n"



; =====================================================================
;  tk34: POLINOMIOS DE UNA ENTRADA (grado 2 o 3) por DIFERENCIAS DIVIDIDAS de Newton.
;  Con los 4 x distintos mas chicos de los ejemplos se calculan d1, d2, d3 en enteros (division EXACTA con signo:
;  si el resto no es 0 no es un polinomio entero). Se pasa a coeficientes y se emite Horner:
;     LD r2,a ; LI r1,c3 ; MUL r1,r2 ; ADDI r1,c2 ; MUL r1,r2 ; ADDI r1,c1 ; MUL r1,r2 ; ADDI r1,c0
;  Se exigen >= 5 ejemplos de entrenamiento; el resto de los ejemplos y los reservados lo comprueban.
; =====================================================================
.equ PX,    0xEA70
.equ PX1,   0xEA71
.equ PX2,   0xEA72
.equ PX3,   0xEA73
.equ PY,    0xEA74
.equ PD1,   0xEA78
.equ PD11,  0xEA79
.equ PD12,  0xEA7A
.equ PD2,   0xEA7B
.equ PD21,  0xEA7C
.equ PD3,   0xEA7D
.equ PS,    0xEA7E
.equ PLAST, 0xEA7F
.equ PBEST, 0xEA80
.equ PBY,   0xEA81
.equ PFND,  0xEA82
.equ PK,    0xEA83
.equ PT0,   0xEA84
.equ PT1,   0xEA85
.equ PT2,   0xEA86
.equ PT3,   0xEA87
.equ PT4,   0xEA88
.equ PC0,   0xEAA0
.equ PC1,   0xEAA1
.equ PC2,   0xEAA2
.equ PC3,   0xEAA3
.equ PDG,   0xEAA4
.equ DR_NEXT, 0xEA6F

pd_sdiv:                        ; r1 = numerador (con signo), r2 = divisor > 0  ->  r1 = cociente (con signo), r4 = resto (0 si exacto)
    MOV r5, r1
    SHRI r5, 31
    JZ r5, ps_p
    LI r6, 0
    SUB r6, r1
    MOV r1, r6
ps_p:
    MOV r6, r1
    DIV r6, r2
    MOV r7, r6
    MUL r7, r2
    MOV r4, r1
    SUB r4, r7
    MOV r1, r6
    JZ r5, ps_e
    LI r6, 0
    SUB r6, r1
    MOV r1, r6
ps_e:
    RET

td_poly:                        ; -> r1 = 0 si instalo un polinomio de grado 2 o 3
    PUSH lr
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    LD r2, r0, TD_N
    SEQI r2, 1
    JZ r2, pp_no
    LD r2, r0, TD_NT
    SLTI r2, 5
    JNZ r2, pp_no
    LI r1, 0
    ST r1, r0, PS
    ST r1, r0, PLAST
pp_s:                           ; el s-esimo x distinto mas chico entre los ejemplos de entrenamiento
    LI r1, 0
    ST r1, r0, PFND
    ST r1, r0, PK
pp_k:
    LD r1, r0, PK
    CALL td_ex
    LD r2, r1, 0
    LD r3, r1, 1
    LD r4, r0, PS
    JZ r4, pp_ok
    LD r5, r0, PLAST
    MOV r6, r5
    SLT r6, r2
    JZ r6, pp_nk
pp_ok:
    LD r5, r0, PFND
    JZ r5, pp_take
    LD r5, r0, PBEST
    MOV r6, r2
    SLT r6, r5
    JZ r6, pp_nk
pp_take:
    ST r2, r0, PBEST
    ST r3, r0, PBY
    LI r5, 1
    ST r5, r0, PFND
pp_nk:
    LD r1, r0, PK
    ADDI r1, 1
    ST r1, r0, PK
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, pp_k
    LD r1, r0, PFND
    JZ r1, pp_no
    LD r2, r0, PS
    LD r1, r0, PBEST
    ST r1, r2, PX
    ST r1, r0, PLAST
    LD r1, r0, PBY
    ST r1, r2, PY
    ADDI r2, 1
    ST r2, r0, PS
    SLTI r2, 4
    JNZ r2, pp_s
    LI r1, 0                    ; d1_i = (y_{i+1}-y_i)/(x_{i+1}-x_i)
    ST r1, r0, PS
pp_d1:
    LD r3, r0, PS
    LD r1, r3, PY+1
    LD r2, r3, PY
    SUB r1, r2
    LD r4, r3, PX1
    LD r5, r3, PX
    SUB r4, r5
    MOV r2, r4
    CALL pd_sdiv
    JNZ r4, pp_no
    LD r3, r0, PS
    ST r1, r3, PD1
    ADDI r3, 1
    ST r3, r0, PS
    SLTI r3, 3
    JNZ r3, pp_d1
    LI r1, 0                    ; d2_i = (d1_{i+1}-d1_i)/(x_{i+2}-x_i)
    ST r1, r0, PS
pp_d2:
    LD r3, r0, PS
    LD r1, r3, PD11
    LD r2, r3, PD1
    SUB r1, r2
    LD r4, r3, PX2
    LD r5, r3, PX
    SUB r4, r5
    MOV r2, r4
    CALL pd_sdiv
    JNZ r4, pp_no
    LD r3, r0, PS
    ST r1, r3, PD2
    ADDI r3, 1
    ST r3, r0, PS
    SLTI r3, 2
    JNZ r3, pp_d2
    LD r1, r0, PD21             ; d3 = (d2_1-d2_0)/(x_3-x_0)
    LD r2, r0, PD2
    SUB r1, r2
    LD r2, r0, PX3
    LD r3, r0, PX
    SUB r2, r3
    CALL pd_sdiv
    JNZ r4, pp_no
    ST r1, r0, PD3
    LD r1, r0, PX               ; sumas simetricas de los x
    LD r2, r0, PX1
    LD r3, r0, PX2
    MOV r4, r1
    ADD r4, r2
    ST r4, r0, PT0              ; x0+x1
    ADD r4, r3
    ST r4, r0, PT1              ; x0+x1+x2
    MOV r4, r1
    MUL r4, r2
    ST r4, r0, PT4              ; x0*x1
    MOV r5, r1
    MUL r5, r3
    ADD r4, r5
    MOV r5, r2
    MUL r5, r3
    ADD r4, r5
    ST r4, r0, PT2              ; x0x1 + x0x2 + x1x2
    LD r4, r0, PT4
    MUL r4, r3
    ST r4, r0, PT3              ; x0*x1*x2
    LD r6, r0, PD3              ; c3 = d3
    ST r6, r0, PC3
    LD r6, r0, PD2              ; c2 = d2 - d3*s1
    LD r7, r0, PD3
    LD r4, r0, PT1
    MUL r7, r4
    SUB r6, r7
    ST r6, r0, PC2
    LD r6, r0, PD1              ; c1 = d1 - d2*(x0+x1) + d3*s2
    LD r7, r0, PD2
    LD r4, r0, PT0
    MUL r7, r4
    SUB r6, r7
    LD r7, r0, PD3
    LD r4, r0, PT2
    MUL r7, r4
    ADD r6, r7
    ST r6, r0, PC1
    LD r6, r0, PY               ; c0 = y0 - d1*x0 + d2*x0*x1 - d3*x0*x1*x2
    LD r7, r0, PD1
    LD r4, r0, PX
    MUL r7, r4
    SUB r6, r7
    LD r7, r0, PD2
    LD r4, r0, PT4
    MUL r7, r4
    ADD r6, r7
    LD r7, r0, PD3
    LD r4, r0, PT3
    MUL r7, r4
    SUB r6, r7
    ST r6, r0, PC0
    LI r1, 3                    ; grado
    LD r2, r0, PC3
    JNZ r2, pp_g
    LI r1, 2
    LD r2, r0, PC2
    JZ r2, pp_no                ; grado <= 1: lo resuelven otras etapas
pp_g:
    ST r1, r0, PDG
    LD r2, r1, PC0              ; coeficiente principal: 1..65535 (LI)
    ADDI r2, -1
    SHRI r2, 16
    JNZ r2, pp_no
    LD r3, r0, PDG              ; los demas deben caber en ADDI con signo
    ADDI r3, -1
pp_r:
    LD r2, r3, PC0
    LI r4, 32768
    ADD r4, r2
    SHRI r4, 16
    JNZ r4, pp_no
    ADDI r3, -1
    MOV r4, r3
    ADDI r4, 1
    JNZ r4, pp_r
    LI r1, 2
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LD r3, r0, PDG
    LD r4, r3, PC0
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LD r3, r0, PDG
    ADDI r3, -1
    ST r3, r0, PK
pp_e:
    LI r1, OP_MUL
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LD r3, r0, PK
    LD r4, r3, PC0
    JZ r4, pp_e0
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
pp_e0:
    LD r3, r0, PK
    ADDI r3, -1
    ST r3, r0, PK
    ADDI r3, 1
    JNZ r3, pp_e
    JMP di_f
pp_no:
    LI r1, 1
    POP lr
    RET

dpp_s:                          ; imprime " + c" o " - c" (nada si c = 0); r1 = c
    PUSH lr
    JZ r1, dpp_z
    MOV r2, r1
    SHRI r2, 31
    JNZ r2, dpp_n
    ST r1, r0, PT0
    LI r1, str_drp
    CALL puts
    LD r1, r0, PT0
    CALL putn
    JMP dpp_z
dpp_n:
    LI r2, 0
    SUB r2, r1
    ST r2, r0, PT0
    LI r1, str_drn
    CALL puts
    LD r1, r0, PT0
    CALL putn
dpp_z:
    POP lr
    RET

dr_poly:                        ; muestra  y = ((c3*a + c2)*a + c1)*a + c0
    PUSH lr
    LI r1, str_dr0
    CALL puts
    LD r1, r0, PDG
    SEQI r1, 3
    JZ r1, dq_2
    LI r1, str_drl
    CALL puts
    LI r1, str_drl
    CALL puts
    LD r1, r0, PC3
    CALL putn
    LI r1, str_dra2
    CALL puts
    LD r1, r0, PC2
    CALL dpp_s
    LI r1, str_drc3
    CALL puts
    LD r1, r0, PC1
    CALL dpp_s
    LI r1, str_drc3
    CALL puts
    LD r1, r0, PC0
    CALL dpp_s
    JMP dq_f
dq_2:
    LI r1, str_drl
    CALL puts
    LD r1, r0, PC2
    CALL putn
    LI r1, str_dra2
    CALL puts
    LD r1, r0, PC1
    CALL dpp_s
    LI r1, str_drc3
    CALL puts
    LD r1, r0, PC0
    CALL dpp_s
dq_f:
    CALL putnl
    POP lr
    RET
str_dra2:   .str "*{"
str_drc3:   .str ")*{"


; =====================================================================
;  tk35: POLINOMIOS DE DOS ENTRADAS con hasta 2 terminos.  Terminos: 0=a 1=b 2=a*a 3=b*b 4=a*b
;     y = m1*T_i + m2*T_j + c      (m1, m2 en 0..63 ; c = y0 - m1*T_i(0) - m2*T_j(0), en 16 bits con signo)
;  Se recorren las 9 parejas (i,j) salvo (a,b), que ya cubre td_dir. Se exigen >= 5 ejemplos de entrenamiento.
; =====================================================================
.equ DQA,   0xEC60
.equ DQB,   0xEC80
.equ DQ_P,  0xEC40
.equ DQ_I,  0xEC41
.equ DQ_J,  0xEC42
.equ DQ_M1, 0xEC43
.equ DQ_M2, 0xEC44
.equ DQ_C,  0xEC45
.equ PER_K,  DQ_I                ; tk41: periodo k de la tabla instalada (en el respaldo de tk_ca)
.equ PER_B,  DQ_J                ;       bits por entrada
.equ PER_M,  DQ_M1               ;       valor minimo (base)
.equ PER_CH, DQ_M2               ;       constante empaquetada: 16 bits altos
.equ PER_CL, DQ_C                ;       16 bits bajos
.equ PER_I,  0xECE3              ;       indices de trabajo
.equ PER_V,  0xECE4               ;       menor entrada de los ejemplos (tk42)
.equ PER_SUG, 0xECE5              ; tk42: sugerencia X+1 de una entrada de la clase que falta (0 = ninguna)
.equ PER_T,  0xECF0              ;       T[0..7]
.equ PER_N,  0xECF8              ;       cuantos ejemplos por clase [0..7]
.equ DQ_K,  0xEC46
.equ DQ_T,  0xEC47
.equ DQ_R,  0xEC4D
.equ DQ_MU, 0xEC4E
.equ DQ_NP, 0xEC4F

dq_tv3:                         ; tk38: r1 = 6 (maximo), 7 (minimo) u 8 (suma) de las entradas, r2 = k -> r1 = valor
    PUSH lr                     ;       (con 2 entradas c := b: no cambia ni el maximo ni el minimo; la suma solo se usa con 3)
    ST r1, r0, Q3_X
    ST r2, r0, Q3_Y
    LI r6, 0
    LD r5, r0, TD_N
    SEQI r5, 3
    ST r5, r0, Q3_Z
    JZ r5, t3_n
    MOV r1, r2
    CALL td_ex
    LD r6, r1, 2
t3_n:
    LD r2, r0, Q3_Y
    LD r3, r2, DX0
    LD r4, r2, DX1
    LD r5, r0, Q3_Z
    JNZ r5, t3_s
    MOV r6, r4
t3_s:
    LD r1, r0, Q3_X
    SLTI r1, 9
    JNZ r1, t3_s8
    LD r1, r0, Q3_X             ; tk39: 9 = c ; 10..15 = max/min de (a,b), (a,c), (b,c)
    SEQI r1, 9
    JZ r1, t3_pr
    MOV r1, r6
    POP lr
    RET
t3_pr:
    LD r1, r0, Q3_X
    ADDI r1, -10
    MOV r5, r1
    ANDI r5, 1                  ; r5 = 1 si es minimo
    SHRI r1, 1                  ; 0 = (a,b), 1 = (a,c), 2 = (b,c)
    JNZ r1, t3_p1
    MOV r6, r4                  ; (a,b)
    JMP t3_pp
t3_p1:
    SEQI r1, 2
    JZ r1, t3_pp                ; (a,c): r3, r6
    MOV r3, r4                  ; (b,c)
t3_pp:
    MOV r1, r3
    MOV r7, r3
    SLT r7, r6                  ; a < c
    MOV r8, r6
    SLT r8, r3                  ; c < a
    JNZ r5, t3_pm
    MOV r8, r7
t3_pm:
    JZ r8, t3_px
    MOV r1, r6
t3_px:
    POP lr
    RET
t3_s8:
    LD r1, r0, Q3_X
    SEQI r1, 8
    JZ r1, t3_o
    MOV r1, r3
    ADD r1, r4
    ADD r1, r6
    POP lr
    RET
t3_o:
    LD r5, r0, Q3_X
    SEQI r5, 6                  ; r5 = 1 si es el maximo
    MOV r1, r3
    MOV r7, r1                  ; con b
    SLT r7, r4
    MOV r8, r4
    SLT r8, r1
    JZ r5, t3_a
    MOV r8, r7
t3_a:
    JZ r8, t3_b
    MOV r1, r4
t3_b:
    MOV r7, r1                  ; con c
    SLT r7, r6
    MOV r8, r6
    SLT r8, r1
    JZ r5, t3_c
    MOV r8, r7
t3_c:
    JZ r8, t3_d
    MOV r1, r6
t3_d:
    POP lr
    RET

dq_tv:                          ; r1 = termino, r2 = k -> r1 = valor del termino en el ejemplo k
    MOV r5, r1
    SLTI r5, 16
    JZ r5, dv_g                 ; tk44
    MOV r5, r1
    SLTI r5, 6
    JZ r5, dq_tv3               ; terminos 6, 7, 8 (max, min, suma)
    LD r3, r2, DX0
    LD r4, r2, DX1
    JZ r1, dv_a
    MOV r5, r1
    SEQI r5, 5
    JNZ r5, dv_z
    MOV r5, r1
    SEQI r5, 1
    JNZ r5, dv_b
    MOV r5, r1
    SEQI r5, 2
    JNZ r5, dv_aa
    MOV r5, r1
    SEQI r5, 3
    JNZ r5, dv_bb
    MOV r1, r3
    MUL r1, r4
    RET
dv_z:
    LI r1, 0
    RET
dv_a:
    MOV r1, r3
    RET
dv_b:
    MOV r1, r4
    RET
dv_aa:
    MOV r1, r3
    MUL r1, r3
    RET
dv_bb:
    MOV r1, r4
    MUL r1, r4
    RET

dq_emt:                         ; emite el termino DQ_T en el registro DQ_R, multiplicado por DQ_MU
    PUSH lr
    LD r1, r0, DQ_R
    ST r1, r0, DQ_RS
    LD r1, r0, DQ_T
    SLTI r1, 16
    JZ r1, de_g                 ; tk44: r^a / r^b (bucle)
    LD r1, r0, DQ_T
    SLTI r1, 6
    JNZ r1, de_old
    LD r1, r0, TD_N
    SEQI r1, 3
    JNZ r1, de_t3
    LD r3, r0, DQ_T             ; tk38 (2 entradas): max (6) = r5, min (7) = r6
    ADDI r3, -1
    LD r1, r0, DQ_R
    SEQI r1, 1
    JNZ r1, de_m2
    ST r3, r0, DQ_RS            ; destino r2: se usa r5/r6 directamente (cada uno aparece una sola vez), sin MOV
    MOV r2, r3
    LD r4, r0, DQ_MU
    SEQI r4, 1
    JNZ r4, de_f
    LI r1, OP_MULI
    LI r3, 0
    LD r4, r0, DQ_MU
    CALL emit_i
    JMP de_f
de_m2:
    LI r1, OP_MOV
    LD r2, r0, DQ_R
    LI r4, 0
    CALL emit_i
    JMP de_m
de_t3:                          ; 3 entradas: suma (8) = c0 + c1 + c2 ; c (9) = c2 ; selectores: el canal que dice el mapa (c5 / c6)
    LD r1, r0, DQ_T
    SEQI r1, 8
    JNZ r1, de_sm
    LI r4, CH+2
    LD r1, r0, DQ_T
    SEQI r1, 9
    JNZ r1, de_ld
    LI r4, CH+5
    LD r1, r0, DQ_T
    LD r2, r0, Q3_SC5
    SEQ r1, r2
    JNZ r1, de_ld
    LI r4, CH+6
de_ld:
    LI r1, OP_LD
    LD r2, r0, DQ_R
    LI r3, 0
    CALL emit_i
    JMP de_m
de_sm:
    LI r1, OP_LD
    LD r2, r0, DQ_R
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_LD
    LI r2, 3
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LI r1, OP_ADD
    LD r2, r0, DQ_R
    LI r3, 3
    LI r4, 0
    CALL emit_i
    LI r1, OP_LD
    LI r2, 3
    LI r3, 0
    LI r4, CH+2
    CALL emit_i
    LI r1, OP_ADD
    LD r2, r0, DQ_R
    LI r3, 3
    LI r4, 0
    CALL emit_i
    JMP de_m
de_old:
    LD r1, r0, DQ_T
    SEQI r1, 1
    JNZ r1, de_b
    LD r1, r0, DQ_T
    JZ r1, de_a
    LD r1, r0, DQ_T
    SEQI r1, 3
    JNZ r1, de_bb
    LI r1, OP_LD                ; a*a, a*b : primero a
    LD r2, r0, DQ_R
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LD r1, r0, DQ_T
    SEQI r1, 4
    JNZ r1, de_ab
    LI r1, OP_MUL               ; a*a
    LD r2, r0, DQ_R
    LD r3, r0, DQ_R
    LI r4, 0
    CALL emit_i
    JMP de_m
de_ab:
    LI r1, OP_LD
    LI r2, 3
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LI r1, OP_MUL
    LD r2, r0, DQ_R
    LI r3, 3
    LI r4, 0
    CALL emit_i
    JMP de_m
de_a:
    LI r1, OP_LD
    LD r2, r0, DQ_R
    LI r3, 0
    LI r4, CH
    CALL emit_i
    JMP de_m
de_b:
    LI r1, OP_LD
    LD r2, r0, DQ_R
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    JMP de_m
de_bb:
    LI r1, OP_LD
    LD r2, r0, DQ_R
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LI r1, OP_MUL
    LD r2, r0, DQ_R
    LD r3, r0, DQ_R
    LI r4, 0
    CALL emit_i
de_m:
    LD r4, r0, DQ_MU
    SEQI r4, 1
    JNZ r4, de_f
    LI r1, OP_MULI
    LD r2, r0, DQ_R
    LI r3, 0
    LD r4, r0, DQ_MU
    CALL emit_i
de_f:
    POP lr
    RET

dq_pm:                          ; r1 = termino, r2 = multiplicador: imprime "m*termino" (sin "1*")
    PUSH lr
    ST r1, r0, DQ_T
    MOV r3, r1
    SLTI r3, 16
    JZ r3, pm_g                 ; tk44
    SLTI r1, 9
    JNZ r1, pm_0
    LD r1, r0, DQ_T             ; tk39: 9..15 (solo con 3 entradas)
    ADDI r1, -9
    LD r1, r1, pm_tab
    ST r1, r0, Q3_X
    JMP pm_00
pm_0:
    LI r1, 0
    ST r1, r0, Q3_X
pm_00:
    MOV r3, r2
    SEQI r3, 1
    JNZ r3, pm_t
    MOV r1, r2
    CALL putn
    LI r1, str_drt
    CALL puts
pm_t:
    LD r1, r0, Q3_X
    JNZ r1, pm_p
    LD r1, r0, DQ_T
    JZ r1, pm_a
    SEQI r1, 1
    JNZ r1, pm_b
    LD r1, r0, DQ_T
    SEQI r1, 2
    JNZ r1, pm_aa
    LD r1, r0, DQ_T
    SEQI r1, 3
    JNZ r1, pm_bb
    LD r1, r0, DQ_T
    SEQI r1, 6
    JNZ r1, pm_mx
    LD r1, r0, DQ_T
    SEQI r1, 7
    JNZ r1, pm_mn
    LD r1, r0, DQ_T
    SEQI r1, 8
    JNZ r1, pm_sm
    LI r1, str_qab
    JMP pm_p
pm_sm:
    LI r1, str_qsm
    JMP pm_p
pm_mx:
    LD r1, r0, TK_NIN           ; (tk66: TD_N es de la busqueda, y una con nombre se muestra sin buscar)
    SEQI r1, 3
    JNZ r1, pm_mx3
    LI r1, str_qmx
    JMP pm_p
pm_mx3:
    LI r1, str_qmx3
    JMP pm_p
pm_mn:
    LD r1, r0, TK_NIN           ; (tk66: TD_N es de la busqueda, y una con nombre se muestra sin buscar)
    SEQI r1, 3
    JNZ r1, pm_mn3
    LI r1, str_qmn
    JMP pm_p
pm_mn3:
    LI r1, str_qmn3
    JMP pm_p
pm_a:
    LI r1, str_dra
    JMP pm_p
pm_b:
    LI r1, str_drb
    JMP pm_p
pm_aa:
    LI r1, str_qaa
    JMP pm_p
pm_bb:
    LI r1, str_qbb
pm_p:
    CALL puts
    POP lr
    RET
str_qga:    .str "^{"
str_qgb:    .str "^|"
str_qaa:    .str "{*{"
str_qbb:    .str "|*|"
str_qab:    .str "{*|"
str_pr1:    .str "tabla que se repite cada "
str_pr2:    .str ": "
str_pr3:    .str ", "
str_pr4:    .str " (segun { mod "
str_pr5:    .str ")"
str_qmx:    .str "max({,|)"
str_qmn:    .str "min({,|)"
str_qmx3:   .str "max({,|,})"
str_qmn3:   .str "min({,|,})"
str_qc:     .str "}"
str_qxac:   .str "max({,})"
str_qnac:   .str "min({,})"
str_qxbc:   .str "max(|,})"
str_qnbc:   .str "min(|,})"
pm_tab:     .word str_qc, str_qmx, str_qmn, str_qxac, str_qnac, str_qxbc, str_qnbc
str_qsm:    .str "({+|+})"


; =====================================================================
;  tk36: MULTIPLICADORES CON SIGNO y hasta 3 terminos entre  0=a 1=b 2=a*a 3=b*b 4=a*b   (5 = termino nulo)
;     y = m0*A + m1*B + m2*C + c        A, B, C = terminos de la fila S de q3_tab
;  Se recorren m0 y m1 con signo (pares: m0 en -63..63, m1 = 0 ; ternas: ambos en -31..31) y el ultimo, m2, se DESPEJA:
;     m2 = (dY - m0*dA - m1*dB) / dC     (division exacta con signo, dY = y[e]-y[0], etc.)  en -4096..4095
;  c sale del primer ejemplo (16 bits con signo) y se comprueban todos los ejemplos. Las ternas piden >= 6 de entrenamiento.
;  1 entrada: solo la pareja (a*a, a), por ejemplo  500 - a*a.
; =====================================================================
.equ DQC,    0xECC0
.equ Q3_SC5, 0xECE0               ; tk39: termino selector que quedo en c5 (slot 0)
.equ Q3_SC6, 0xECE1               ;       y en c6 (slot 1)
.equ Q3_NSL, 0xECE2               ;       cuantos selectores se instalaron (= slot de la combinacion)
.equ Q3_S,   0xECA0
.equ Q3_NS,  0xECA1
.equ Q3_E,   0xECA2
.equ Q3_DA,  0xECA3
.equ Q3_DB,  0xECA4
.equ Q3_DC,  0xECA5
.equ Q3_DY,  0xECA6
.equ Q3_M0,  0xECA7
.equ Q3_M1,  0xECA8
.equ Q3_M2,  0xECA9
.equ Q3_C,   0xECAA
.equ Q3_T0,  0xECAB
.equ Q3_T1,  0xECAC
.equ Q3_T2,  0xECAD
.equ Q3_LO,  0xECAE
.equ Q3_EN,  0xECAF
.equ Q3_K,   0xECB0
.equ Q3_P,   0xECB1
.equ Q3_I,   0xECB2
.equ Q3_A,   0xECB3
.equ Q3_CD,  0xECB4
.equ Q3_X,   0xECB5               ; tk38
.equ Q3_Y,   0xECB6
.equ Q3_Z,   0xECB7
.equ DQ_RS,  0xECBF               ; tk38: registro donde quedo el termino emitido (lo usa el ADD/SUB siguiente)

q3_tab:                         ; 10 parejas (B = 5, termino nulo) y 10 ternas
    .word 1,5,0, 2,5,0, 3,5,0, 4,5,0, 2,5,1, 3,5,1, 4,5,1, 3,5,2, 4,5,2, 4,5,3
    .word 2,1,0, 3,1,0, 4,1,0, 3,2,0, 4,2,0, 4,3,0, 3,2,1, 4,2,1, 4,3,1, 4,3,2
    .word 7,5,6, 6,5,0, 6,5,1, 7,5,0, 7,5,1                     ; tk38 (2 entradas): m*min + n*max + c, y max/min con a o b
    .word 7,5,8, 6,5,8, 7,6,8                                   ; tk38 (3 entradas): max, min y suma de a, b, c
                                ; tk39 (3 entradas): max3/min3 con una entrada; selectores de pares (10..15) con una entrada; dos selectores de pares
    .word 6,5,9, 6,5,0, 6,5,1, 7,5,9, 7,5,0, 7,5,1, 10,5,9, 10,5,0
    .word 10,5,1, 11,5,9, 11,5,0, 11,5,1, 12,5,9, 12,5,0, 12,5,1, 13,5,9
    .word 13,5,0, 13,5,1, 14,5,9, 14,5,0, 14,5,1, 15,5,9, 15,5,0, 15,5,1
    .word 10,5,11, 10,5,12, 10,5,13, 10,5,14, 10,5,15, 11,5,12, 11,5,13, 11,5,14
    .word 11,5,15, 12,5,13, 12,5,14, 12,5,15, 13,5,14, 13,5,15, 14,5,15
    .word 0,1,9                                                 ; tk46 (3 entradas): a, b y c, lineal con signo

td_q3:                          ; -> r1 = 0 si instalo una regla  y = m0*A + m1*B + m2*C + c  (con signo)
    PUSH lr
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r2, r1, 2
    ST r2, r0, TD_NT
    LD r2, r0, TD_N
    SLTI r2, 4
    JZ r2, q3_no
    LD r2, r0, TD_NT
    SLTI r2, 5
    JNZ r2, q3_no
    LD r1, r0, MP_ON            ; tk62: sobre columnas nuevas, solo las parejas y solo con 2 columnas (el resto es caro)
    JZ r1, q3_ns0
    LD r2, r0, TD_N
    SEQI r2, 2
    JZ r2, q3_no
    LI r1, 10
    ST r1, r0, Q3_NS
    JMP q3_ns
q3_ns0:
    LI r1, 83                   ; tk44: filas de q3_tab + 15 geometricas generadas (tk46: 68 de tabla)
    ST r1, r0, Q3_NS
q3_ns:
    LI r1, 0
    ST r1, r0, Q3_K
q3_f:
    LD r1, r0, Q3_K
    CALL td_ex
    LD r3, r0, Q3_K
    LD r2, r1, 0
    ST r2, r3, DX0
    LI r2, 0
    LD r4, r0, TD_N
    SLTI r4, 2
    JNZ r4, q3_f1
    LD r2, r1, 1
q3_f1:
    ST r2, r3, DX1
    LD r4, r0, TD_N
    ADD r4, r1
    LD r4, r4, 0
    ST r4, r3, DYY
    ADDI r3, 1
    ST r3, r0, Q3_K
    LD r2, r0, TD_NT
    SLT r3, r2
    JNZ r3, q3_f
    LI r1, 0
    ST r1, r0, Q3_S
q3_set:
    LD r1, r0, Q3_S
    MOV r3, r1
    SLTI r3, 68
    JZ r3, q3_geo               ; tk44: las filas 68..82 (geometricas) no estan en la tabla
    MULI r1, 3
    LI r2, q3_tab
    ADD r1, r2
    LD r2, r1, 0
    ST r2, r0, Q3_T0
    LD r2, r1, 1
    ST r2, r0, Q3_T1
    LD r2, r1, 2
    ST r2, r0, Q3_T2
q3_set2:
    LD r2, r0, Q3_T1            ; las ternas piden >= 6 ejemplos de entrenamiento
    SEQI r2, 5
    JNZ r2, q3_np
    LD r2, r0, TD_NT
    SLTI r2, 6
    JNZ r2, q3_nxs
q3_np:
    LD r2, r0, TD_N             ; terminos que no sirven: 1 entrada -> los que usan b (1, 3, 4, 6, 7, 8);
    LIW r7, 0xFF00FFDA          ; tk39: terminos 0..15. 1 entrada: 1,3,4,6..15 ; 2 entradas: 8..15 ; 3 entradas: a*a, b*b, a*b
                                ; tk44: 16..23 = r^a, 24..31 = r^b: 1 entrada prohibe r^b ; 3 entradas, todos
    SEQI r2, 1
    JNZ r2, q3_mk
    LD r2, r0, TD_N
    LI r7, 65280
    SEQI r2, 2
    JNZ r2, q3_mk
    LIW r7, 0xFFFF001C
q3_mk:
    LI r5, 0
q3_b:
    LD r3, r5, Q3_T0
    MOV r4, r7
    SHR r4, r3
    ANDI r4, 1
    JNZ r4, q3_nxs
    ADDI r5, 1
    MOV r6, r5
    SLTI r6, 3
    JNZ r6, q3_b
q3_s1:
    LI r1, 0
    ST r1, r0, Q3_K
q3_t:
    LD r1, r0, Q3_T0
    LD r2, r0, Q3_K
    CALL dq_tv
    LD r2, r0, Q3_K
    ST r1, r2, DQA
    LD r1, r0, Q3_T1
    LD r2, r0, Q3_K
    CALL dq_tv
    LD r2, r0, Q3_K
    ST r1, r2, DQB
    LD r1, r0, Q3_T2
    LD r2, r0, Q3_K
    CALL dq_tv
    LD r2, r0, Q3_K
    ST r1, r2, DQC
    ADDI r2, 1
    ST r2, r0, Q3_K
    LD r3, r0, TD_NT
    SLT r2, r3
    JNZ r2, q3_t
    LI r1, 1                    ; e = primer ejemplo donde C cambia respecto del ejemplo 0
    ST r1, r0, Q3_E
q3_e:
    LD r1, r0, Q3_E
    LD r2, r0, TD_NT
    MOV r3, r1
    SLT r3, r2
    JZ r3, q3_nxs
    LD r2, r1, DQC
    LD r3, r0, DQC
    SUB r2, r3
    JNZ r2, q3_e1
    ADDI r1, 1
    ST r1, r0, Q3_E
    JMP q3_e
q3_e1:
    ST r2, r0, Q3_DC
    LD r1, r0, Q3_E
    LD r2, r1, DQA
    LD r3, r0, DQA
    SUB r2, r3
    ST r2, r0, Q3_DA
    LD r2, r1, DQB
    LD r3, r0, DQB
    SUB r2, r3
    ST r2, r0, Q3_DB
    LD r2, r1, DYY
    LD r3, r0, DYY
    SUB r2, r3
    ST r2, r0, Q3_DY
    LD r2, r0, Q3_DC            ; dC > 0: si es negativa se cambia el signo de toda la ecuacion
    SHRI r2, 31
    JZ r2, q3_pos
    LI r5, 0
    LD r2, r0, Q3_DC
    SUB r5, r2
    ST r5, r0, Q3_DC
    LI r5, 0
    LD r2, r0, Q3_DA
    SUB r5, r2
    ST r5, r0, Q3_DA
    LI r5, 0
    LD r2, r0, Q3_DB
    SUB r5, r2
    ST r5, r0, Q3_DB
    LI r5, 0
    LD r2, r0, Q3_DY
    SUB r5, r2
    ST r5, r0, Q3_DY
q3_pos:
    LD r1, r0, Q3_T1
    SEQI r1, 5
    ST r1, r0, Q3_P             ; 1 = pareja
    JNZ r1, q3_lp
    LI r1, 0
    ADDI r1, -31
    ST r1, r0, Q3_LO
    LI r1, 32
    ST r1, r0, Q3_EN
    JMP q3_lg
q3_lp:
    LI r1, 0
    ADDI r1, -63
    ST r1, r0, Q3_LO
    LI r1, 64
    ST r1, r0, Q3_EN
q3_lg:
    LD r1, r0, Q3_LO
    ST r1, r0, Q3_M0
q3_m0:
    LD r1, r0, Q3_P
    JZ r1, q3_m1t
    LI r1, 0
    ST r1, r0, Q3_M1
    JMP q3_m1
q3_m1t:
    LD r1, r0, Q3_LO
    ST r1, r0, Q3_M1
q3_m1:
    LD r1, r0, Q3_DY            ; m2 = (dY - m0*dA - m1*dB) / dC
    LD r2, r0, Q3_M0
    LD r3, r0, Q3_DA
    MUL r2, r3
    SUB r1, r2
    LD r2, r0, Q3_M1
    LD r3, r0, Q3_DB
    MUL r2, r3
    SUB r1, r2
    LD r2, r0, Q3_DC
    CALL pd_sdiv
    JNZ r4, q3_nx1
    MOV r2, r1
    ADDI r2, 4096
    SHRI r2, 13
    JNZ r2, q3_nx1              ; m2 fuera de -4096..4095
    ST r1, r0, Q3_M2
    LD r2, r0, Q3_M0
    LD r3, r0, Q3_M1
    OR r2, r3
    OR r2, r1
    JZ r2, q3_nx1               ; todo cero: seria una constante
    LD r1, r0, Q3_M0            ; c = y0 - m0*A0 - m1*B0 - m2*C0
    LD r2, r0, DQA
    MUL r1, r2
    LD r3, r0, Q3_M1
    LD r2, r0, DQB
    MUL r3, r2
    ADD r1, r3
    LD r3, r0, Q3_M2
    LD r2, r0, DQC
    MUL r3, r2
    ADD r1, r3
    LD r5, r0, DYY
    SUB r5, r1
    LI r6, 32768
    ADD r6, r5
    SHRI r6, 16
    JNZ r6, q3_nx1
    ST r5, r0, Q3_C
    LI r1, 1
    ST r1, r0, Q3_K
q3_k:
    LD r1, r0, Q3_K
    LD r2, r0, TD_NT
    MOV r3, r1
    SLT r3, r2
    JZ r3, q3_hit
    LD r2, r1, DQA
    LD r3, r0, Q3_M0
    MUL r2, r3
    LD r4, r1, DQB
    LD r3, r0, Q3_M1
    MUL r4, r3
    ADD r2, r4
    LD r4, r1, DQC
    LD r3, r0, Q3_M2
    MUL r4, r3
    ADD r2, r4
    LD r3, r0, Q3_C
    ADD r2, r3
    LD r4, r1, DYY
    SEQ r2, r4
    JZ r2, q3_nx1
    ADDI r1, 1
    ST r1, r0, Q3_K
    JMP q3_k
q3_hit:
    CALL td_inst_q3
    JZ r1, q3_ok
q3_nx1:
    LD r1, r0, Q3_P
    JNZ r1, q3_nx0
    LD r1, r0, Q3_M1
    ADDI r1, 1
    ST r1, r0, Q3_M1
    LD r2, r0, Q3_EN
    SEQ r1, r2
    JZ r1, q3_m1
q3_nx0:
    LD r1, r0, Q3_M0
    ADDI r1, 1
    ST r1, r0, Q3_M0
    LD r2, r0, Q3_EN
    SEQ r1, r2
    JZ r1, q3_m0
q3_nxs:
    LD r1, r0, Q3_S
    ADDI r1, 1
    ST r1, r0, Q3_S
    LD r2, r0, Q3_NS
    SLT r1, r2
    JNZ r1, q3_set
q3_no:
    LI r1, 1
    POP lr
    RET
q3_ok:
    LI r1, 0
    POP lr
    RET

td_inst_q3:                     ; instala y comprueba la regla de td_q3 -> r1 = 0 si vale
    PUSH lr                     ; orden: primero los terminos positivos, luego los negativos (asi una terna densa cabe en 16 palabras);
    LI r1, 4                    ; si todos son negativos se parte de la constante: LI r1, c
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    ST r1, r0, DQ_NP
    LI r1, 1
    ST r1, r0, Q3_CD            ; 1 = la constante se suma al final con ADDI
    LD r1, r0, TD_N
    SEQI r1, 3
    JZ r1, i3_s0
    CALL td_sel3                ; tk39, 3 entradas: los selectores usados van a los slots 0, 1 (c5, c6); la combinacion al siguiente
    JNZ r1, di_no
    JMP i3_nop
i3_s0:
    LI r5, 0                    ; tk38, 2 entradas: si algun termino usado es max/min, primero se ordena el par: r5 = max, r6 = min
    LI r6, 0
i3_s:
    LD r2, r5, Q3_M0
    JZ r2, i3_s1
    LD r3, r5, Q3_T0
    SLTI r3, 6
    JNZ r3, i3_s1
    LD r3, r5, Q3_T0            ; tk44: r^a / r^b no son max/min
    SLTI r3, 16
    JZ r3, i3_s1
    LI r6, 1
i3_s1:
    ADDI r5, 1
    MOV r2, r5
    SLTI r2, 3
    JNZ r2, i3_s
    JZ r6, i3_nop
    CALL td_pro_ord
i3_nop:
    LI r5, 0                    ; ¿hay algun multiplicador positivo?
    LI r6, 0
i3_h:
    LD r2, r5, Q3_M0
    JZ r2, i3_h1
    SHRI r2, 31
    JNZ r2, i3_h1
    LI r6, 1
i3_h1:
    ADDI r5, 1
    MOV r2, r5
    SLTI r2, 3
    JNZ r2, i3_h
    JNZ r6, i3_go
    LD r4, r0, Q3_C             ; todos negativos: acumulador = constante (si es negativa se parte de 0 y se suma al final)
    MOV r5, r4
    SHRI r5, 31
    JNZ r5, i3_k0
    LI r5, 0
    ST r5, r0, Q3_CD
    JMP i3_k1
i3_k0:
    LI r4, 0
i3_k1:
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LI r1, 1
    ST r1, r0, DQ_NP
i3_go:
    LI r1, 0
    ST r1, r0, Q3_I
i3_l:
    LD r1, r0, Q3_I
    SEQI r1, 6
    JNZ r1, i3_c
    LD r1, r0, Q3_I
    MOV r6, r1
    SLTI r6, 3                  ; r6 = 1 en la pasada de positivos
    JNZ r6, i3_ix
    ADDI r1, -3
i3_ix:
    LD r2, r1, Q3_M0
    JZ r2, i3_nx
    MOV r4, r2
    SHRI r4, 31                 ; r4 = 1 si es negativo
    XOR r6, r4
    JZ r6, i3_nx                ; (positivos en la pasada 0, negativos en la 1)
    LD r3, r1, Q3_T0
    ST r3, r0, DQ_T
    JNZ r4, i3_neg
    ST r2, r0, DQ_MU
    LD r6, r0, DQ_NP
    JNZ r6, i3_p2
    LI r1, 1
    ST r1, r0, DQ_R
    CALL dq_emt
    LI r1, 1
    ST r1, r0, DQ_NP
    JMP i3_nx
i3_p2:
    LI r1, 2
    ST r1, r0, DQ_R
    CALL dq_emt
    LI r1, OP_ADD
    LI r2, 1
    LD r3, r0, DQ_RS
    LI r4, 0
    CALL emit_i
    JMP i3_nx
i3_neg:
    LI r5, 0                    ; multiplicador negativo: |m| y se resta
    SUB r5, r2
    ST r5, r0, DQ_MU
    LI r1, 2
    ST r1, r0, DQ_R
    CALL dq_emt
    LI r1, OP_SUB
    LI r2, 1
    LD r3, r0, DQ_RS
    LI r4, 0
    CALL emit_i
i3_nx:
    LD r1, r0, Q3_I
    ADDI r1, 1
    ST r1, r0, Q3_I
    JMP i3_l
i3_c:
    LD r1, r0, Q3_CD
    JZ r1, i3_f
    LD r4, r0, Q3_C
    JZ r4, i3_f
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
i3_f:
    LD r1, r0, TD_N
    SEQI r1, 3
    JZ r1, di_f
    CALL emit_fin               ; 3 entradas: la combinacion va al slot siguiente a los selectores
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, di_no
    LD r2, r0, Q3_NSL
    CALL td_put5
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, di_no
    CALL validar_prueba
    JNZ r1, di_no
    LD r1, r0, DR_NEXT
    ST r1, r0, DR_SHOW
    LI r1, 0
    POP lr
    RET

td_sel3:                        ; tk39: instala un modulo por cada termino selector usado (m != 0) -> r1 = 0 si todo vale
    PUSH lr
    LI r1, 0
    ST r1, r0, Q3_NSL
    ST r1, r0, Q3_SC5
    ST r1, r0, Q3_SC6
    ST r1, r0, Q3_I
ts3_l:
    LD r1, r0, Q3_I
    LD r2, r1, Q3_M0
    JZ r2, ts3_n
    LD r2, r1, Q3_T0
    MOV r3, r2
    SLTI r3, 6
    JNZ r3, ts3_n
    MOV r3, r2
    SEQI r3, 8
    JNZ r3, ts3_n
    MOV r3, r2
    SEQI r3, 9
    JNZ r3, ts3_n
    LD r1, r0, Q3_NSL           ; r2 = termino selector: va a c5 (primero) o c6
    ST r2, r1, Q3_SC5
    CALL ts3_mod
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, ts3_f
    LD r2, r0, Q3_NSL
    CALL td_put5
    LD r1, r0, Q3_NSL
    ADDI r1, 1
    ST r1, r0, Q3_NSL
ts3_n:
    LD r1, r0, Q3_I
    ADDI r1, 1
    ST r1, r0, Q3_I
    SLTI r1, 3
    JNZ r1, ts3_l
    LI r1, 0
ts3_f:
    LI r2, 0
    ST r2, r0, PRO_N
    POP lr
    RET

ts3_mod:                        ; r2 = termino selector -> arma en PRO_W el modulo que deja su valor en c5 + Q3_NSL
    PUSH lr
    LI r1, 0
    ST r1, r0, PRO_N
    MOV r1, r2
    SLTI r1, 8
    JZ r1, ts3_p
    LI r1, t3_max               ; 6 = maximo de las 3, 7 = minimo
    SEQI r2, 6
    JNZ r2, ts3_c
    LI r1, t3_min
ts3_c:
    LI r2, PRO_W
    LI r3, 13
    CALL copiar
    LI r1, 13
    ST r1, r0, PRO_N
    LI r1, 11
    LD r2, r0, Q3_NSL
    ADDI r2, CH+5
    CALL patch_imm
    POP lr
    RET
ts3_p:                          ; 10..15: LD r1,cI ; LD r2,cJ ; MOV r4,.. ; SLT r4,.. ; JZ r4,+1 ; MOV r1,r2 ; ST ; RET
    ADDI r2, -10
    ST r2, r0, Q3_X
    SHRI r2, 1
    LI r4, CH                   ; I = a salvo en (b,c)
    MOV r3, r2
    SEQI r3, 2
    JZ r3, ts3_i
    LI r4, CH+1
ts3_i:
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LD r2, r0, Q3_X
    SHRI r2, 1
    LI r4, CH+2                 ; J = c salvo en (a,b)
    JNZ r2, ts3_j
    LI r4, CH+1
ts3_j:
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LD r5, r0, Q3_X
    ANDI r5, 1                  ; 1 = minimo
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    JZ r5, ts3_a
    LI r3, 2
ts3_a:
    LI r4, 0
    CALL emit_i
    LD r5, r0, Q3_X
    ANDI r5, 1
    LI r1, OP_SLT
    LI r2, 4
    LI r3, 2
    JZ r5, ts3_b
    LI r3, 1
ts3_b:
    LI r4, 0
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 4
    LI r3, 0
    LI r4, 1
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    LD r4, r0, Q3_NSL
    ADDI r4, CH+5
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    POP lr
    RET
t3_max:                         ; LD r1,c0 ; LD r2,c1 ; LD r3,c2 ; r1 = max (2 comparaciones con salto) ; ST r1,c5 ; RET
    .word 0x1b104100, 0x1b204101, 0x1b304102, 0x3410000, 0xd420000, 0x1e400001, 0x3120000, 0x3410000, 0xd430000, 0x1e400001, 0x3130000, 0x1c104105, 0x22000000
t3_min:                         ; igual con el minimo ; ST r1,c6
    .word 0x1b104100, 0x1b204101, 0x1b304102, 0x3420000, 0xd410000, 0x1e400001, 0x3120000, 0x3430000, 0xd410000, 0x1e400001, 0x3130000, 0x1c104106, 0x22000000

td_pro_ord:                     ; emite 8 palabras:  r5 = max(a,b), r6 = min(a,b)
    PUSH lr
    LI r1, OP_LD
    LI r2, 5
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LI r1, OP_LD
    LI r2, 6
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 5
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 6
    LI r4, 0
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 3
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 5
    LI r4, 0
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 5
    LI r3, 6
    LI r4, 0
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 6
    LI r3, 3
    LI r4, 0
    CALL emit_i
    POP lr
    RET

dr_q3:                          ; muestra  y = m0*A + m1*B + m2*C + c  (con signos)
    PUSH lr
    LI r1, str_dr0
    CALL puts
    LI r1, 0
    ST r1, r0, DQ_NP
    ST r1, r0, Q3_I
p3_l:
    LD r1, r0, Q3_I
    SEQI r1, 3
    JNZ r1, p3_c
    LD r1, r0, Q3_I
    LD r2, r1, Q3_M0
    JZ r2, p3_nx
    MOV r3, r2
    SHRI r3, 31
    JNZ r3, p3_neg
    ST r2, r0, Q3_A
    LD r4, r0, DQ_NP
    JZ r4, p3_g
    LI r1, str_drp
    CALL puts
    JMP p3_g
p3_neg:
    LI r5, 0
    SUB r5, r2
    ST r5, r0, Q3_A
    LD r4, r0, DQ_NP
    JNZ r4, p3_n1
    LI r1, str_qm
    CALL puts
    JMP p3_g
p3_n1:
    LI r1, str_drn
    CALL puts
p3_g:
    LD r1, r0, Q3_I
    LD r1, r1, Q3_T0
    LD r2, r0, Q3_A
    CALL dq_pm
    LI r1, 1
    ST r1, r0, DQ_NP
p3_nx:
    LD r1, r0, Q3_I
    ADDI r1, 1
    ST r1, r0, Q3_I
    JMP p3_l
p3_c:
    LD r1, r0, Q3_C
    CALL dpp_s
    CALL putnl
    POP lr
    RET
str_qm:     .str "-"

td_inst_dir:                    ; instala la regla deducida (DR_MD, DR_M1, DR_M2, DR_C, DR_P) y la comprueba -> r1 = 0 si vale
    PUSH lr
    LI r1, 1
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH
    CALL emit_i
    LD r1, r0, DR_MD
    JZ r1, di_a
    LI r1, OP_XORI
    LI r2, 1
    LI r3, 0
    LD r4, r0, DR_C
    CALL emit_i
    JMP di_f
di_a:
    LD r1, r0, DR_M1
    JNZ r1, di_m
    LI r1, OP_LD                ; m1 = 0: la regla solo usa b
    LI r2, 1
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LD r4, r0, DR_M2
    JMP di_q
di_m:
    LD r4, r0, DR_M1
di_q:
    SEQI r4, 1
    JNZ r4, di_2
    LD r1, r0, DR_M1
    JNZ r1, di_q1
    LD r4, r0, DR_M2
    JMP di_q2
di_q1:
    LD r4, r0, DR_M1
di_q2:
    LI r1, OP_MULI
    LI r2, 1
    LI r3, 0
    CALL emit_i
di_2:
    LD r1, r0, DR_M1
    JZ r1, di_c                ; solo b: ya esta en r1
    LD r1, r0, DR_M2
    JZ r1, di_c
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    LI r4, CH+1
    CALL emit_i
    LD r4, r0, DR_M2
    SEQI r4, 1
    JNZ r4, di_3
    LI r1, OP_MULI
    LI r2, 2
    LI r3, 0
    LD r4, r0, DR_M2
    CALL emit_i
di_3:
    LI r1, OP_ADD
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
di_c:
    LD r4, r0, DR_C
    JZ r4, di_p
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
di_p:
    LD r4, r0, DR_P
    JZ r4, di_f
    LI r1, OP_MODI
    LI r2, 1
    LI r3, 0
    CALL emit_i
di_f:
    CALL emit_fin
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, di_no
    LI r2, 0
    CALL td_put5
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar
    JNZ r1, di_no
    CALL validar_prueba
    JNZ r1, di_no
    LD r1, r0, DR_NEXT
    ST r1, r0, DR_SHOW
    LI r1, 0
    POP lr
    RET
di_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

td_cond2:                       ; una entrada: si (condición) E1 sino E2, E = constante o cadena de hasta 2 pasos de a -> r1 = 0 si instaló
    PUSH lr
    CALL tk_reloj               ; tk47
    JNZ r1, tc2_sin
    LI r1, 0
    ST r1, r0, TD_ID
tc2f_l:
    CALL td_flags
    LD r1, r0, TD_ID
    ADDI r1, 1
    ST r1, r0, TD_ID
    SLTI r1, 66
    JNZ r1, tc2f_l
    LI r1, 0
    LI r2, 66
tc2z:
    ADDI r2, -1
    ST r1, r2, TDAA
    ST r1, r2, TDBB
    JNZ r2, tc2z
    ST r1, r0, TD_FD
    CALL td_deep_prep
    LI r1, 0
    ST r1, r0, TD_K
tc2y:
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 0
    LD r2, r0, TD_K
    ST r1, r2, TDY
    ADDI r2, 1
    ST r2, r0, TD_K
    LD r3, r0, TD_NT
    SLT r2, r3
    JNZ r2, tc2y
    LI r1, 0
    ST r1, r0, TD_O3
tc2c:                           ; constantes 0..15
    LD r1, r0, TD_NT
tc2cw:
    ADDI r1, -1
    LD r2, r0, TD_O3
    ST r2, r1, TDW
    JNZ r1, tc2cw
    LD r2, r0, TD_O3
    SHLI r2, 2
    ORI r2, 1
    ST r2, r0, TD_DS
    CALL td_vis
    CALL td_chk
    JZ r1, tc2_ok
    LD r1, r0, TD_O3
    ADDI r1, 1
    ST r1, r0, TD_O3
    SLTI r1, 16
    JNZ r1, tc2c
    LI r1, 0                    ; tk46: también cada salida de entrenamiento > 15 como constante
    ST r1, r0, TD_KD
tc2d:
    LD r1, r0, TD_KD
    LD r2, r1, TDY
    MOV r3, r2
    SLTI r3, 16
    JNZ r3, tc2dn
    LD r1, r0, TD_NT
tc2dw:
    ADDI r1, -1
    ST r2, r1, TDW
    JNZ r1, tc2dw
    SHLI r2, 2
    ORI r2, 1
    ST r2, r0, TD_DS
    CALL td_vis
    CALL td_chk
    JZ r1, tc2_ok
tc2dn:
    LD r1, r0, TD_KD
    ADDI r1, 1
    ST r1, r0, TD_KD
    LD r2, r0, TD_NT
    SLT r1, r2
    JNZ r1, tc2d
    LI r1, 0
    ST r1, r0, TD_I
tc2l1:                          ; un paso
    LD r1, r0, TD_NT
    LD r2, r0, TD_I
    MULI r2, 20
tc2l1w:
    ADDI r1, -1
    MOV r3, r2
    ADD r3, r1
    LD r3, r3, TDT
    ST r3, r1, TDW
    JNZ r1, tc2l1w
    LD r2, r0, TD_I
    SHLI r2, 2
    ORI r2, 2
    ST r2, r0, TD_DS
    CALL td_vis
    CALL td_chk
    JZ r1, tc2_ok
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tc2l1
    LI r1, 0
    ST r1, r0, TD_I
tc2i:                           ; dos pasos
    CALL tk_reloj               ; tk47
    JNZ r1, tc2_sin
    LI r1, 0
    ST r1, r0, TD_O2
tc2o:
    LI r1, 0
    ST r1, r0, TD_P2
tc2p:
    CALL td_v2
    CALL td_setadd
    JNZ r1, tc2nx
    LD r2, r0, TD_I
    SHLI r2, 2
    ORI r2, 3
    LD r3, r0, TD_O2
    SHLI r3, 10
    OR r2, r3
    LD r3, r0, TD_P2
    SHLI r3, 15
    OR r2, r3
    ST r2, r0, TD_DS
    CALL td_vis
    CALL td_chk
    JZ r1, tc2_ok
tc2nx:
    LD r1, r0, TD_P2
    ADDI r1, 1
    ST r1, r0, TD_P2
    SLTI r1, 12
    JNZ r1, tc2p
    LD r1, r0, TD_O2
    ADDI r1, 1
    ST r1, r0, TD_O2
    LD r2, r0, TD_NO
    SLT r1, r2
    JNZ r1, tc2o
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tc2i
tc2_sin:
    LI r1, 1
    POP lr
    RET
tc2_ok:
    LI r1, 0
    POP lr
    RET

tk_mostrar:
    PUSH lr
    LI r1, str_tk7
    CALL puts
    CALL tk_ver                 ; tk43: la cruz se muestra con sus dos partes
    LD r1, r0, CZ_ON
    JNZ r1, tkm_f               ; tk43: la cruz no respeta los reservados (dice aparte cuantos sueltos acierta)
    LD r1, r0, TK_NT
    JZ r1, tkm_f
    LI r1, str_tkr
    LD r2, r0, DR_SHOW          ; tk56: td_frac y td_si si miran los reservados: no se dice que no se usaron
    SLTI r2, 6
    JNZ r2, tkm_r
    LI r1, str_tkr2
tkm_r:
    CALL puts
tkm_f:
    LD r1, r0, PQ_ON            ; tk65: esa prueba la va a pedir el
    JNZ r1, tkm_g
    LD r1, r0, TK_HINT
    JZ r1, tkm_g
    LI r1, str_drh1
    CALL puts
    LD r1, r0, TK_HINT
    ADDI r1, -1
    CALL putn
    LD r1, r0, TK_H2            ; tk56
    JZ r1, tkm_h
    LI r1, 32
    CALL putc
    LD r1, r0, TK_H2
    ADDI r1, -1
    CALL putn
    LD r1, r0, TK_H3            ; tk63
    JZ r1, tkm_h
    CALL putsp
    LD r1, r0, TK_H3
    ADDI r1, -1
    CALL putn
tkm_h:
    LI r1, str_drh2
    CALL puts
tkm_g:
    POP lr
    RET

str_tk0:    .str "== modo teclado: vos das los ejemplos, el sistema busca la regla ==\n"
str_tk1:    .str "Cuantas entradas tiene tu problema (1, 2 o 3)? "
str_tk2:    .str "Ejemplo "
str_tk3:    .str " (entradas y despues la salida; Enter vacio = listo): "
str_tk4:    .str "Necesito al menos 3 ejemplos.\n"
str_tk5:    .str "Escribi las entradas y despues la salida (numeros separados por espacios).\n"
str_tk6:    .str "Buscando una regla que cumpla todos los ejemplos...\n"
str_tk7:    .str "Encontre una regla:\n"
str_tk8:    .str "Probame (escribi las entradas; Enter vacio = terminar): "
str_tk9:    .str "Escribi exactamente las entradas del problema.\n"
str_tka:    .str "= "
str_tkb:    .str "No encontre una regla que cumpla todos los ejemplos (revisa que sean consistentes).\n"
str_tkc:    .str "[fin del modo teclado]\n"
str_tkp1:   .str "Recuerdo "
str_tkp2:   .str " regla(s) aprendida(s) en sesiones anteriores.\n"
str_tkp3:   .str "[guardado: ahora recuerdo "
str_tkp4:   .str " regla(s)]\n"
str_tkp5:   .str "[esta regla no se guarda: tiene un tope, es una cruz o es demasiado larga]\n"
str_tkp6:   .str "[no la guardo: con menos de 6 ejemplos no puedo comprobar que sea la regla correcta]\n"
str_tkn:    .str "problema dado por el teclado"
str_tkr:    .str "(ademas acerto 2 ejemplos que reserve y no use para buscarla)\n"
str_tkr2:   .str "(cumple todos tus ejemplos)\n"
str_tkq:    .str "(2 ejemplos quedaron reservados para comprobar: las reglas que no los cumplian se descartaron)\n"
str_tkw:    .str "(ojo: los bucles solo cuentan hasta 15; con numeros mayores el resultado puede estar mal)\n"
str_tkm:    .str "Escribi un solo numero: 1, 2 o 3.\n"
str_tkz:    .str "(numero demasiado grande: el maximo es 59999)\n"
str_tkd:    .str "Es correcto? (Enter = si; si no, escribi la salida correcta): "
str_tke:    .str "Escribi un solo numero: la salida correcta.\n"
str_tkf:    .str "Ya tengo 20 ejemplos: no puedo agregar mas.\n"
str_tkg:    .str "(no uso numeros negativos)\n"
str_tkh:    .str "Con ese ejemplo no encuentro una regla (revisa que sea consistente). Me quedo con la anterior.\n"

; =====================================================================
;  tk43: DATOS EN CRUZ (2 entradas).  Si toda la búsqueda falló y los ejemplos
;  forman una cruz (>= 5 con b = b0, >= 5 con a = a0, >= 3 sueltos), se busca
;  G(a) con la línea b = b0 y H(b) con la línea a = a0 (dos búsquedas de 1
;  entrada con el mismo ciclo), y se acepta  y = G(a) + H(b) - c  o
;  y = G(a) * H(b) / c  (c = G(a0) = H(b0)) solo si acierta TODOS los ejemplos.
;  En cada consulta se corren G y H por separado y se combinan.
; =====================================================================
.equ CZ_ON,   0xED00            ; 1 = regla en cruz instalada
.equ CZ_TIPO, 0xED01            ; 1 = suma, 2 = producto
.equ CZ_C,    0xED02            ; c = G(a0) = H(b0)
.equ CZ_A0,   0xED03
.equ CZ_B0,   0xED04
.equ CZ_NS,   0xED05            ; ejemplos sueltos (no se usan para buscar G ni H: solo comprueban)
.equ CZ_X,    0xED06            ; temporales
.equ CZ_Y,    0xED07
.equ CZ_GA,   0xED08
.equ CZ_R,    0xED09
.equ CZ_I,    0xED0A
.equ CZ_PT,   0xED0B
.equ CZ_P,    0xED0C
.equ CZ_SNH,  0xED0D
.equ CZ_G,    0xED10            ; regla G: bloque de P_EST (160) + variables con que se muestra (29) = 189 palabras
.equ CZ_H,    0xEDD0            ; regla H (189)
.equ CZ_TAM,  397               ; CZ_ON .. fin de CZ_H (0xED00..0xEE8C)
.equ CZ_MG,   0xEE90            ; copia de MGEN mientras se buscan G y H (96)

tk_cruz:                        ; -> r1 = 0 si instaló la regla en cruz (CZ_ON = 1)
    PUSH lr
    LI r1, 1
    LD r2, r0, TK_NIN
    SEQI r2, 2
    JZ r2, cz_x                 ; solo 2 entradas (las búsquedas de G y H, de 1 entrada, no vuelven a entrar)
    LD r1, r0, SG_NH
    ST r1, r0, CZ_SNH
    LI r1, 1
    ST r1, r0, CL_SUB           ; tk46: las búsquedas de G y H no prueban ni cruz ni tope (cuidado 1 de la revisión)
    LI r1, MGEN
    LI r2, CZ_MG
    LI r3, 96
    CALL copiar                 ; los ejemplos de la persona (vuelven a MGEN al final)
    LI r1, 0
    CALL cz_moda                ; a0 = la a más repetida (línea B: a = a0)
    ST r1, r0, CZ_A0
    SLTI r2, 5
    JNZ r2, cz_no
    LI r1, 1
    CALL cz_moda                ; b0 = la b más repetida (línea A: b = b0)
    ST r1, r0, CZ_B0
    SLTI r2, 5
    JNZ r2, cz_no
    LI r3, CZ_MG+4              ; sueltos: a != a0 y b != b0
    LD r4, r0, TK_K
    LI r6, 0
cz_s:
    LD r5, r3, 0
    LD r7, r0, CZ_A0
    SEQ r5, r7
    LD r7, r3, 1
    LD r8, r0, CZ_B0
    SEQ r7, r8
    OR r5, r7
    SEQI r5, 0
    ADD r6, r5
    ADDI r3, 3
    ADDI r4, -1
    JNZ r4, cz_s
    ST r6, r0, CZ_NS
    SLTI r6, 3                  ; >= 3 sueltos: con 2 (y salidas 0/1) pasaban reglas casuales (medido: 10 de 100 -> 2 de 100)
    JNZ r6, cz_no
    LI r1, 2
    ST r1, r0, SG_NH            ; sin sugerencias ni segunda opinión dentro de las búsquedas de G y H
    LI r1, 1
    ST r1, r0, TK_NIN
    LI r1, 1                    ; línea A: b = b0 -> G(a)
    LD r2, r0, CZ_B0
    LI r3, CZ_G
    CALL cz_sub
    JNZ r1, cz_no
    LI r1, 0                    ; línea B: a = a0 -> H(b)
    LD r2, r0, CZ_A0
    LI r3, CZ_H
    CALL cz_sub
    JNZ r1, cz_no
    LI r1, CZ_G                 ; cruce: c = G(a0) tiene que ser H(b0)
    LD r2, r0, CZ_A0
    CALL cz_eval
    ST r1, r0, CZ_C
    LI r1, CZ_H
    LD r2, r0, CZ_B0
    CALL cz_eval
    LD r2, r0, CZ_C
    SUB r1, r2
    JNZ r1, cz_no
    LI r1, 1
    ST r1, r0, CZ_TIPO          ; 1 = suma, 2 = producto
cz_v:
    CALL cz_valida
    JZ r1, cz_si
    LD r1, r0, CZ_TIPO
    ADDI r1, 1
    ST r1, r0, CZ_TIPO
    SEQI r1, 3
    JZ r1, cz_v
cz_no:
    LI r1, 1
    JMP cz_fin
cz_si:
    LI r1, 1
    ST r1, r0, CZ_ON
    LI r1, 0
cz_fin:                         ; todo vuelve como estaba antes de la cruz (cuidado 1 de la revisión)
    ST r1, r0, CZ_R
    LI r1, CZ_MG
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LI r1, 2
    ST r1, r0, TK_NIN
    LI r1, 1
    ST r1, r0, TK_KM
    LD r1, r0, CZ_SNH
    ST r1, r0, SG_NH
    LI r1, 0
    ST r1, r0, TK_HINT
    ST r1, r0, PER_SUG
    ST r1, r0, DR_SHOW
    ST r1, r0, CL_SUB           ; tk46
    LD r1, r0, CZ_R
cz_x:
    POP lr
    RET

cz_moda:                        ; r1 = campo (0 = a, 1 = b) -> r1 = el valor más repetido, r2 = cuántas veces
    LI r9, CZ_MG+4
    ADD r9, r1
    MOV r3, r9
    LD r7, r0, TK_K
    LI r5, 0
    LI r6, 0
cm_i:
    LD r4, r3, 0
    LI r2, 0
    MOV r10, r9
    LD r8, r0, TK_K
cm_j:
    LD r11, r10, 0
    SEQ r11, r4
    ADD r2, r11
    ADDI r10, 3
    ADDI r8, -1
    JNZ r8, cm_j
    MOV r11, r5
    SLT r11, r2
    JZ r11, cm_n
    MOV r5, r2
    MOV r6, r4
cm_n:
    ADDI r3, 3
    ADDI r7, -1
    JNZ r7, cm_i
    MOV r1, r6
    MOV r2, r5
    RET

cz_sub:                         ; r1 = campo fijo (0 = a, 1 = b), r2 = su valor, r3 = destino -> r1 = 0 si halló la regla de 1 entrada
    PUSH lr
    ST r3, r0, CZ_P
    LI r3, CZ_MG+4              ; misión de 1 entrada en MGEN: los ejemplos de esa línea (x = el otro campo), sin reservados
    LD r4, r0, TK_K
    LI r5, MGEN+4
    LI r6, 0
    LI r7, 1
    SUB r7, r1
cl_l:
    MOV r8, r3
    ADD r8, r1
    LD r8, r8, 0
    SEQ r8, r2
    JZ r8, cl_n
    MOV r8, r3
    ADD r8, r7
    LD r8, r8, 0
    ST r8, r5, 0
    LD r8, r3, 2
    ST r8, r5, 1
    ADDI r5, 2
    ADDI r6, 1
cl_n:
    ADDI r3, 3
    ADDI r4, -1
    JNZ r4, cl_l
    LI r1, 1
    ST r1, r0, MGEN+1
    ST r6, r0, MGEN+2
    ST r0, r0, MGEN+3
    LI r1, 0                    ; como una búsqueda nueva: constantes 0..3 primero, sin sugerencias ni regla mostrada
    ST r1, r0, TK_KM
    ST r1, r0, TK_HINT
    ST r1, r0, PER_SUG
    ST r1, r0, DR_SHOW
    CALL tkb_sub
    JNZ r1, csb_f
    LD r1, r0, CZ_P
    CALL rs_save
    LI r1, 0
csb_f:
    POP lr
    RET
tkb_sub:                        ; el ciclo de búsqueda de tk_buscar, sin armar la cabecera ni imprimir
    PUSH lr
    JMP tkb_t

rs_save:                        ; r1 = destino: copia la regla instalada (bloque de P_EST + variables con que se muestra)
    PUSH lr
    MOV r2, r1
    LI r1, P_EST
    LI r3, 160
    CALL copiar
    LI r1, DR_M1                ; DR_M1 .. DR_SHOW (12, con TK_HINT)
    LI r3, 12
    CALL copiar
    ST r0, r2, -2               ; la copia lleva TK_HINT = 0: las partes de la cruz no traen sugerencias
    LI r1, PC0
    LI r3, 5
    CALL copiar
    LI r1, DQ_I
    LI r3, 5
    CALL copiar
    LI r1, Q3_M0
    LI r3, 7
    CALL copiar
    POP lr
    RET

rs_load:                        ; r1 = origen: instala una regla copiada con rs_save
    PUSH lr
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LI r2, DR_M1
    LI r3, 12
    CALL copiar
    LI r2, PC0
    LI r3, 5
    CALL copiar
    LI r2, DQ_I
    LI r3, 5
    CALL copiar
    LI r2, Q3_M0
    LI r3, 7
    CALL copiar
    POP lr
    RET

cz_eval:                        ; r1 = regla (CZ_G o CZ_H), r2 = x -> r1 = lo que da esa regla con c0 = x
    PUSH lr
    ST r2, r0, CZ_X
    CALL rs_load
    LI r2, 0
    LI r4, 8
ce_z:
    ST r2, r4, CH-1
    ADDI r4, -1
    JNZ r4, ce_z
    LD r2, r0, CZ_X
    ST r2, r0, CH
    CALL correr_cadena
    LD r1, r0, CH+7
    POP lr
    RET

cz_pred:                        ; r1 = a, r2 = b -> r1 = y de la cruz, r2 = resto de la división (producto; 0 = exacta)
    PUSH lr
    ST r2, r0, CZ_Y
    MOV r2, r1
    LI r1, CZ_G
    CALL cz_eval
    ST r1, r0, CZ_GA
    LD r2, r0, CZ_Y
    LI r1, CZ_H
    CALL cz_eval
    LD r2, r0, CZ_GA
    LD r3, r0, CZ_C
    LD r4, r0, CZ_TIPO
    SEQI r4, 1
    JZ r4, cp_m
    ADD r1, r2
    SUB r1, r3
    LI r2, 0
    JMP cp_f
cp_m:
    MUL r1, r2
    MOV r2, r1
    MOD r2, r3
    DIV r1, r3
cp_f:
    POP lr
    RET

cz_valida:                      ; -> r1 = 0 si la cruz (CZ_TIPO) acierta TODOS los ejemplos (líneas, sueltos y reservados)
    PUSH lr
    LI r1, 1
    LD r2, r0, CZ_TIPO
    SEQI r2, 2
    LD r3, r0, CZ_C
    SEQI r3, 0
    AND r2, r3
    JNZ r2, cv_f                ; producto con c = 0: no
    LD r1, r0, TK_K
    ST r1, r0, CZ_I
    LI r1, CZ_MG+4
    ST r1, r0, CZ_PT
cv_l:
    LD r3, r0, CZ_PT
    LD r1, r3, 0
    LD r2, r3, 1
    CALL cz_pred
    LD r3, r0, CZ_PT
    LD r3, r3, 2
    SUB r1, r3
    OR r1, r2                   ; distinto, o división no exacta
    JNZ r1, cv_f
    LD r3, r0, CZ_PT
    ADDI r3, 3
    ST r3, r0, CZ_PT
    LD r1, r0, CZ_I
    ADDI r1, -1
    ST r1, r0, CZ_I
    JNZ r1, cv_l
cv_f:
    POP lr
    RET

tk_czq:                         ; consulta con la cruz instalada: a = TKS, b = TKS+1
    LD r1, r0, TKS
    LD r2, r0, TKS+1
    CALL cz_pred
    ST r1, r0, CH+7
    JMP tk_ok2

tk_ver:                         ; muestra la regla instalada (la cruz, con sus dos partes)
    LD r1, r0, CR_ON            ; tk63
    JNZ r1, cr_ver
    LD r1, r0, CZ_ON
    JNZ r1, cz_mostrar
    PUSH lr
    LD r1, r0, MP_S
    JZ r1, tkv_1
    CALL mp_ver                 ; tk62
tkv_1:
    CALL imprimir_cadena
    LD r1, r0, TK_NIN
    CALL tk_resumen             ; tk47: si es un polinomio, "en resumen: y = ..."
    POP lr
    RET

cz_mostrar:
    PUSH lr
    LI r1, str_cz0
    CALL puts
    LI r1, str_czs
    LD r2, r0, CZ_TIPO
    SEQI r2, 1
    JNZ r2, czm_1
    LI r1, str_czp
czm_1:
    CALL puts
    LD r1, r0, CZ_C
    CALL putn
    CALL putnl
    LI r1, str_czg
    CALL puts
    LD r1, r0, CZ_B0
    CALL putn
    LI r1, str_czd
    CALL puts
    LI r1, CZ_G
    CALL rs_load
    CALL imprimir_cadena
    LI r1, 1
    CALL tk_resumen             ; tk47
    LI r1, str_czh
    CALL puts
    LD r1, r0, CZ_A0
    CALL putn
    LI r1, str_czb
    CALL puts
    LI r1, CZ_H
    CALL rs_load
    LI r1, 1
    ST r1, r0, SI_VN            ; tk47: en H la entrada c0 es b
    CALL imprimir_cadena
    LI r1, 1
    CALL tk_resumen
    ST r0, r0, SI_VN
    LI r1, str_cv1
    CALL puts
    LD r1, r0, CZ_NS
    CALL putn
    LI r1, str_cv2
    CALL puts
    POP lr
    RET

str_cz0:    .str "   y = G(a) "
str_czs:    .str "+ H(b) - "
str_czp:    .str "* H(b) / "
str_czg:    .str "   G(a): y con b = "
str_czd:    .str ":\n"
str_czh:    .str "   H(b): y con a = "
str_czb:    .str " (su entrada es b):\n"
str_cv1:    .str "(ademas acerto "
str_cv2:    .str " ejemplos sueltos, que no use para buscarla)\n"

; =====================================================================
;  tk44: TERMINOS GEOMETRICOS en td_q3.  t = 16 + (r - 2) es r^a ; t = 24 + (r - 2) es r^b ; r = 2..6.
;  Filas 67..81 (generadas): (r^a, nulo, a), (r^a, nulo, b), (r^b, nulo, a)  ->  y = m*r^x + n*(a o b) + c
;  El modulo calcula r^(x AND 15) con el bucle que acepta el verificador:
;     LD r3, c0|c1 ; LI R, |m| ; ANDI r3, 15 ; JZ r3, +3 ; t: MULI R, r ; ADDI r3, -1 ; JNZ r3, t
;  salvo r = 2, que va sin bucle y vale hasta x = 31 (como las cadenas con SHL):  LD r3, c0|c1 ; LI R, |m| ; SHL R, r3
; =====================================================================
q3_geo:                         ; r1 = Q3_S (68..82): s = Q3_S - 68, g = s mod 5 (r = g + 2), tipo = s div 5
    ADDI r1, -68
    MOV r2, r1
    MODI r2, 5
    DIVI r1, 5
    ADDI r2, 16                 ; r^a
    MOV r3, r1
    SEQI r3, 2
    SHLI r3, 3
    ADD r2, r3                  ; tipo 2: r^b
    ST r2, r0, Q3_T0
    LI r2, 5
    ST r2, r0, Q3_T1
    SEQI r1, 1                  ; el otro termino: b en el tipo 1, a en los otros
    ST r1, r0, Q3_T2
    JMP q3_set2

dv_g:                           ; (de dq_tv) r1 = termino geometrico, r2 = k -> r1 = r^(x AND 15) en 32 bits
    LD r3, r2, DX0
    MOV r5, r1
    SLTI r5, 24
    JNZ r5, dv_g1
    LD r3, r2, DX1
dv_g1:
    ANDI r1, 7                  ; r - 2 (16 y 24 son multiplos de 8)
    ADDI r1, 2
    LI r4, 1
    MOV r5, r1
    SEQI r5, 2
    JZ r5, dv_g0
    SHL r4, r3                  ; r = 2: 1 << (x AND 31), igual que el SHL del modulo
    JMP dv_g3
dv_g0:
    ANDI r3, 15
dv_g2:
    JZ r3, dv_g3
    MUL r4, r1
    ADDI r3, -1
    JMP dv_g2
dv_g3:
    MOV r1, r4
    RET

de_g:                           ; (de dq_emt) |m| * r^x en el registro DQ_R, contador r3
    LI r4, CH
    LD r1, r0, DQ_T
    SLTI r1, 24
    JNZ r1, de_g1
    LI r4, CH+1
de_g1:
    LI r1, OP_LD                ; LD r3, r0, c0|c1
    LI r2, 3
    LI r3, 0
    CALL emit_i
    LI r1, OP_LI                ; LI R, |m|
    LD r2, r0, DQ_R
    LI r3, 0
    LD r4, r0, DQ_MU
    CALL emit_i
    LD r1, r0, DQ_T
    ANDI r1, 7
    JNZ r1, de_g2
    LI r1, OP_SHL               ; r = 2: SHL R, r3 (sin bucle)
    LD r2, r0, DQ_R
    LI r3, 3
    LI r4, 0
    CALL emit_i
    JMP de_f
de_g2:
    LI r1, OP_ANDI              ; ANDI r3, 15
    LI r2, 3
    LI r3, 0
    LI r4, BUCLE_M
    CALL emit_i
    LI r1, OP_JZ                ; JZ r3, +3 (con 0 no entra)
    LI r2, 3
    LI r3, 0
    LI r4, 3
    CALL emit_i
    LD r4, r0, DQ_T             ; t: MULI R, r
    ANDI r4, 7
    ADDI r4, 2
    LI r1, OP_MULI
    LD r2, r0, DQ_R
    LI r3, 0
    CALL emit_i
    LI r1, OP_ADDI              ; ADDI r3, -1
    LI r2, 3
    LI r3, 0
    LI r4, 65535
    CALL emit_i
    LI r1, OP_JNZ               ; JNZ r3, t
    LI r2, 3
    LI r3, 0
    LI r4, 65533
    CALL emit_i
    JMP de_f

pm_g:                           ; (de dq_pm) "m*r^a" / "m*r^b" (sin "1*")
    MOV r3, r2
    SEQI r3, 1
    JNZ r3, pm_g1
    MOV r1, r2
    CALL putn
    LI r1, str_drt
    CALL puts
pm_g1:
    LD r1, r0, DQ_T
    ANDI r1, 7
    ADDI r1, 2
    CALL putn
    LI r1, str_qga
    LD r2, r0, DQ_T
    SLTI r2, 24
    JNZ r2, pm_p
    LI r1, str_qgb
    JMP pm_p

; =====================================================================
;  tk46: TOPES Y PISOS.  Si todo falló (también la cruz): K = la salida más grande (tope) o la más chica (piso)
;  de los ejemplos de entrenamiento; F = los que valen K (>= 2), R = los demás (>= 5).  Se busca E con R
;  (búsqueda interna liviana: una pasada, sin tk_dos) y se agrega un slot con el corte:  y = min(E, K)  o  y = max(E, K) (con signo).
;  No se intenta si R tiene menos de 4 salidas distintas, ni si el arranque ya usó 1300 millones de pasos.
;  Vale solo si la cadena entera acierta TODO el entrenamiento y los 2 reservados.
; =====================================================================
.equ CL_ON,   0xED0E            ; 0 = no hay corte; si no: tipo (1 tope, 2 piso) + 4 * slot (dentro de la zona que respalda tk_ca)
.equ CL_K,    0xED0F            ; el valor del corte
.equ CL_SUB,  0xECE6            ; 1 mientras corre una búsqueda interna (cruz o tope): ni cruz ni tope adentro
.equ CL_T,    0xECE7            ; tipo que se está probando
.equ CL_NE,   0xECE8            ; palabras por ejemplo (entradas + 1)
.equ CL_NR,   0xECE9
.equ CL_R,    0xECEA
.equ CL_SNH,  0xECEB
.equ TD_KD,   0xECEC            ; (td_cond2) índice de las constantes deducidas

tk_tope:                        ; -> r1 = 0 si instaló el tope o el piso
    PUSH lr
    LI r1, 1
    LD r2, r0, CL_SUB
    JNZ r2, tt_x                ; nunca dentro de una búsqueda interna
    LD r2, r0, SG_NH
    ST r2, r0, CL_SNH
    LD r2, r0, TK_NIN
    ADDI r2, 1
    ST r2, r0, CL_NE
    LI r1, MGEN
    LI r2, CZ_MG
    LI r3, 96
    CALL copiar                 ; los ejemplos de la persona (vuelven antes de validar)
    CALL tt_doble               ; tk48: tope y piso a la vez (si los dos extremos se repiten)
    JZ r1, tt_x
    LI r1, 1
    ST r1, r0, CL_T
tt_t:
    LD r1, r0, CLOCK            ; presupuesto (tk47): se cuentan los pasos de ESTA busqueda; el del arranque
    LD r2, r0, TK_T0            ; lo cuida el corte blando (LIM_PASOS)
    SUB r1, r2
    LIW r2, 1300000000          ; si esta busqueda ya uso 1300 millones, no se empieza otra búsqueda interna
    SLT r1, r2
    JZ r1, tt_nada
    CALL tt_prueba
    JZ r1, tt_x
    LD r1, r0, CL_T
    ADDI r1, 1
    ST r1, r0, CL_T
    SEQI r1, 3
    JZ r1, tt_t
tt_nada:
    LI r1, 1
tt_x:
    POP lr
    RET

tt_prueba:                      ; tipo CL_T -> r1 = 0 si instaló
    PUSH lr
    LD r6, r0, CZ_MG+2          ; ejemplos de entrenamiento (los reservados no se tocan)
    LD r7, r0, CL_NE
    LI r3, CZ_MG+4
    ADD r3, r7
    ADDI r3, -1                 ; r3 = &y del ejemplo 0
    LD r4, r3, 0                ; K = y del ejemplo 0
    MOV r5, r6
tpe_k:                           ; K = máximo (tope) o mínimo (piso)
    LD r1, r3, 0
    MOV r2, r4
    LD r8, r0, CL_T
    SEQI r8, 1
    JZ r8, tpe_k2
    SLT r2, r1                  ; tope: K < y ?
    JMP tpe_k3
tpe_k2:
    MOV r2, r1
    SLT r2, r4                  ; piso: y < K ?
tpe_k3:
    JZ r2, tpe_k4
    MOV r4, r1
tpe_k4:
    ADD r3, r7
    ADDI r5, -1
    JNZ r5, tpe_k
    ST r4, r0, CL_K
    LI r3, CZ_MG+4              ; misión interna en MGEN: los ejemplos de entrenamiento con y != K, sin reservados
    LI r5, MGEN+4
    LI r8, 0                    ; nR
tpe_c:
    MOV r9, r3
    ADD r9, r7
    LD r9, r9, -1               ; y
    SEQ r9, r4
    JNZ r9, tpe_cn
    MOV r1, r3
    MOV r2, r5
    MOV r9, r3                  ; (copiar pisa r1..r4)
    ST r4, r0, CL_R
    MOV r3, r7
    PUSH r9
    PUSH r5
    CALL copiar
    POP r5
    POP r3
    LD r4, r0, CL_R
    LD r7, r0, CL_NE
    ADD r5, r7
    ADDI r8, 1
tpe_cn:
    ADD r3, r7
    ADDI r6, -1
    JNZ r6, tpe_c
    ST r8, r0, CL_NR
    LI r1, 1
    MOV r2, r8
    SLTI r2, 5
    JNZ r2, tpe_no               ; R >= 5
    LD r2, r0, CZ_MG+2
    SUB r2, r8
    SLTI r2, 2
    JNZ r2, tpe_no               ; F >= 2
    LI r9, 0                    ; R tiene que variar: >= 4 salidas distintas (con salidas al azar de pocos valores no se intenta)
    LI r3, MGEN+4
    LD r7, r0, CL_NE
    MOV r10, r8
tpe_d:
    MOV r11, r3
    ADD r11, r7
    LD r11, r11, -1
    LI r12, MGEN+4
tpe_d2:
    MOV r13, r12
    SUB r13, r3
    JZ r13, tpe_dv
    MOV r13, r12
    ADD r13, r7
    LD r13, r13, -1
    SEQ r13, r11
    JNZ r13, tpe_dn
    ADD r12, r7
    JMP tpe_d2
tpe_dv:
    ADDI r9, 1
tpe_dn:
    ADD r3, r7
    ADDI r10, -1
    JNZ r10, tpe_d
    LI r1, 1
    SLTI r9, 4
    JNZ r9, tpe_no
    ST r8, r0, MGEN+2
    ST r0, r0, MGEN+3
    LI r1, 0                    ; búsqueda interna liviana: una sola pasada (constantes 0..3) y sin tk_dos
    ST r1, r0, TK_KM
    ST r1, r0, TK_HINT
    ST r1, r0, PER_SUG
    ST r1, r0, DR_SHOW
    LI r1, 2
    ST r1, r0, SG_NH
    LI r1, 2                    ; 2 = búsqueda interna del tope (tkb_r se saltea tk_dos y la segunda pasada)
    ST r1, r0, CL_SUB
    CALL tkb_sub
    ST r1, r0, CL_R
    LI r1, CZ_MG                ; vuelve todo ANTES de validar (cuidado 3 de la revisión)
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LI r1, 1
    ST r1, r0, TK_KM
    LD r1, r0, CL_SNH
    ST r1, r0, SG_NH
    LI r1, 0
    ST r1, r0, TK_HINT
    ST r1, r0, PER_SUG
    ST r1, r0, CL_SUB
    LD r1, r0, CL_R
    JNZ r1, tpe_no               ; no hay E
    LI r2, NSLOT                ; primer slot libre después del último activo
tpe_s:
    ADDI r2, -1
    LD r3, r2, P_EST
    JNZ r3, tpe_s1
    JNZ r2, tpe_s
tpe_s1:
    ADDI r2, 1
    LI r1, 1
    MOV r3, r2
    SLTI r3, NSLOT
    JZ r3, tpe_no                ; sin lugar para el corte (cuidado 2 de la revisión)
    ST r2, r0, CL_R
    LI r1, 0
    ST r1, r0, PRO_N
    LI r1, OP_LD                ; LD r1, c7 ; LI r2, K ; MOV r3, r1
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    LD r4, r0, CL_K
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LD r1, r0, CL_T
    SEQI r1, 1
    JZ r1, tpe_pi
    LI r1, OP_SLT               ; tope: SLT r3, r2 ; JNZ r3, +1
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r1, OP_JNZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
    JMP tpe_fi
tpe_pi:                          ; piso: SHRI r3, 31 ; MOV r4, r1 ; SLT r4, r2 ; OR r3, r4 ; JZ r3, +1
    LI r1, OP_SHRI
    LI r2, 3
    LI r3, 0
    LI r4, 31
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 4
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLT
    LI r2, 4
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r1, OP_OR
    LI r2, 3
    LI r3, 4
    LI r4, 0
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
tpe_fi:                          ; MOV r1, r2 ; ST r1, c7 ; RET
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    CALL emit_fin
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, tpe_no
    LD r2, r0, CL_R
    CALL td_put5
    LI r1, 0
    ST r1, r0, V_DOS
    CALL evaluar                ; todo el entrenamiento (R y F)
    JNZ r1, tpe_qu
    CALL validar_prueba         ; y los 2 reservados
    JNZ r1, tpe_qu
    LD r1, r0, CL_R
    SHLI r1, 2
    LD r2, r0, CL_T
    OR r1, r2
    ST r1, r0, CL_ON
    LI r1, 0
    JMP tpe_f
tpe_qu:
    LD r2, r0, CL_R             ; se quita el corte
    ST r0, r2, P_EST
tpe_no:                          ; (MGEN puede tener la misión interna a medio armar)
    LI r1, CZ_MG
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LI r1, 1
tpe_f:
    POP lr
    RET

im_cl:                          ; (de imprimir_modulo) "   slot n: tope: y = min(y, K)"
    ST r1, r0, V_TMP
    CALL put_prefijo
    LD r2, r0, CL_ON            ; tk48: tope y piso a la vez
    ANDI r2, 3
    SEQI r2, 3
    JNZ r2, imc_3
    LI r1, str_cl1
    LD r2, r0, CL_ON
    ANDI r2, 3
    SEQI r2, 1
    JNZ r2, imc_1
    LI r1, str_cl2
imc_1:
    CALL puts
    LD r1, r0, CL_K
    CALL putn
    LI r1, str_cl3
    CALL puts
    POP lr
    RET

str_cl1:    .str "tope: y = min(y, "
str_cl2:    .str "piso: y = max(y, "
str_cl3:    .str ")\n"

; =====================================================================
;  tk47: LA REGLA SE MUESTRA COMO FORMULA Y CORTE BLANDO DEL PRESUPUESTO DE PASOS
;  A. "en resumen: y = ..." si la cadena es un polinomio de las entradas: el grado sale de
;     una interpretacion abstracta del codigo de los modulos (sin saltos, LD/ST solo de canales)
;     y los coeficientes, de correr la cadena real en puntos fijos (diferencias finitas);
;     se comprueba en dos puntos que no se usaron. Con tope / piso: min(...) / max(...).
;  B. Los modulos si/entonces (td_cond1, td_cond2, enum_cond) se muestran con su condicion
;     y sus dos ramas en vez de "pieza levantada" (se lee el modulo entero antes de imprimir).
;  C. El modo teclado deja de buscar al pasar LIM_PASOS (la maquina corta a los 2000 millones):
;     se avisa, la sesion sigue y al terminar se guarda la regla confirmada.
; =====================================================================
.equ TK_SINT, 0xF100            ; 1 = este arranque ya paso LIM_PASOS: las fases terminan sin buscar
.equ TK_T0,   0xF101            ; CLOCK al empezar la busqueda (el guardia del tope cuenta solo esta busqueda)
.equ SI_VN,   0xF102            ; 1 = el canal c0 se llama b (parte H de la cruz)
.equ SI_P,    0xF110            ; modulo que se lee: direccion, palabras, indice
.equ SI_N,    0xF111
.equ SI_I,    0xF112
.equ SI_M1,   0xF113            ; lo que tienen r1 / r2: 0x80000000 + canal, 0x20000000 + constante, 0 = no se sabe
.equ SI_M2,   0xF114
.equ SI_CX,   0xF115            ; condicion: operando izquierdo, tipo (0 <, 1 =, 2 impar), operando derecho, negada
.equ SI_CO,   0xF116
.equ SI_CY,   0xF117
.equ SI_NG,   0xF118
.equ SI_B0,   0xF119            ; primera palabra de la rama "si no", el JZ, el ST, el canal destino
.equ SI_J,    0xF11A
.equ SI_S,    0xF11B
.equ SI_Z,    0xF11C
.equ SI_E1,   0xF11D            ; fin de la expresion que se lee, bufer, temporales
.equ SI_BF,   0xF11E
.equ SI_T,    0xF11F
.equ SI_K,    0xF120
.equ SI_T2,   0xF121
.equ SI_EA,   0xF130            ; rama "si": base, pasos, 4 simbolos, 4 operandos
.equ SI_EB,   0xF140            ; rama "si no"
.equ RZ_N,    0xF150            ; entradas del polinomio
.equ RZ_T,    0xF151            ; slot del tope / piso (apagado mientras se sondea) y su estado
.equ RZ_TE,   0xF152
.equ RZ_G,    0xF153            ; grado
.equ RZ_S,    0xF154            ; temporales
.equ RZ_W,    0xF155
.equ RZ_E,    0xF156
.equ RZ_I,    0xF157
.equ RZ_V,    0xF158
.equ RZ_PR,   0xF159
.equ RZ_J,    0xF15A
.equ RZ_DC,   0xF160            ; grado de cada canal (8)
.equ RZ_DR,   0xF168            ; grado de cada registro (16)
.equ RZ_X,    0xF178            ; punto que se sondea (3)
.equ RZ_F0,   0xF17B            ; f(0), f(e_i), f(2 e_i), f(e_i + e_j)
.equ RZ_F1,   0xF17C
.equ RZ_F2,   0xF17F
.equ RZ_FP,   0xF182
.equ RZ_C,    0xF188            ; coeficientes: a^3, aa, ab, ac, bb, bc, cc, a, b, c, constante (11)

tk_reloj:                       ; -> r1 = 1 si este arranque ya paso LIM_PASOS (queda TK_SINT = 1); usa r1, r2
    LD r1, r0, TK_SINT
    JNZ r1, tkrl_f
    LD r1, r0, CLOCK
    LIW r2, LIM_PASOS
    SLT r1, r2
    XORI r1, 1
    ST r1, r0, TK_SINT
tkrl_f:
    RET

str_tks0:   .str "Se me termino el tiempo de calculo de este arranque"
str_tks1:   .str " antes de probar todo (no quiere decir que no haya regla).\n"
str_tks2:   .str ": no pude buscar con ese ejemplo (para buscar mas, volve a arrancar). Me quedo con la anterior.\n"

; ---------------------------------------------------------------------
;  B. si/entonces:  LD r1,cI [; LD r2,cJ] ; MOV r3,rX ; (SLTI k | SEQI k | ANDI 1 | SLT | SEQ) r3 ;
;     [XORI r3,1] ; E_no ; JZ r3,+n ; E_si ; ST r4,cZ ; RET     (E calcula r4)
; ---------------------------------------------------------------------
si_w:                           ; palabra SI_I (SI_I++) -> r2 = op, r3 = rd, r4 = rs, r5 = imm; op 255 si no hay mas
    LD r1, r0, SI_I
    MOV r2, r1
    ADDI r2, 1
    ST r2, r0, SI_I             ; (avanza siempre, aunque no haya palabra)
    LD r2, r0, SI_N
    MOV r3, r1
    SLT r3, r2
    JZ r3, siw_x
    LD r2, r0, SI_P
    ADD r2, r1
    LD r5, r2, 0
    MOV r2, r5
    SHRI r2, 24
    MOV r3, r5
    SHRI r3, 20
    ANDI r3, 15
    MOV r4, r5
    SHRI r4, 16
    ANDI r4, 15
    ANDI r5, 65535
    RET
siw_x:
    LI r2, 255
    RET

si_canal:                       ; r4 = rs, r5 = imm de un LD/ST -> r1 = 0x80000000 + canal (0 si no es un canal con base r0)
    LI r1, 0
    JNZ r4, sic_f
    MOV r1, r5
    ADDI r1, 0-CH
    MOV r6, r1
    SLTI r6, 8
    JZ r6, sic_n
    LUI r6, 32768
    OR r1, r6
    RET
sic_n:
    LI r1, 0
sic_f:
    RET

si_reg:                         ; r1 = registro -> r1 = lo que tiene (solo r1 y r2; 0 si no se sabe)
    MOV r6, r1
    SEQI r6, 1
    JZ r6, sir_2
    LD r1, r0, SI_M1
    RET
sir_2:
    SEQI r1, 2
    JZ r1, sir_f
    LD r1, r0, SI_M2
sir_f:
    RET

si_leer:                        ; el modulo del slot V_TMP: -> r1 = 0 si es un si/entonces (quedan leidas sus partes)
    PUSH lr
    LD r1, r0, V_TMP
    LD r2, r1, P_NC
    ST r2, r0, SI_N
    SHLI r1, 4
    ADDI r1, P_MODS
    ST r1, r0, SI_P
    ST r0, r0, SI_I
    ST r0, r0, SI_M1
    ST r0, r0, SI_M2
    ST r0, r0, SI_NG
    CALL si_w                   ; LD r1, cI
    SEQI r2, OP_LD
    JZ r2, sil_no
    SEQI r3, 1
    JZ r3, sil_no
    CALL si_canal
    JZ r1, sil_no
    ST r1, r0, SI_M1
    CALL si_w                   ; LD r2, cJ (puede no estar)
    MOV r6, r2
    SEQI r6, OP_LD
    JZ r6, sil_c
    SEQI r3, 2
    JZ r3, sil_no
    CALL si_canal
    JZ r1, sil_no
    ST r1, r0, SI_M2
    CALL si_w
sil_c:                          ; MOV r3, r1 | r2
    SEQI r2, OP_MOV
    JZ r2, sil_no
    SEQI r3, 3
    JZ r3, sil_no
    MOV r1, r4
    CALL si_reg
    JZ r1, sil_no
    ST r1, r0, SI_CX
    CALL si_w                   ; la condicion (escribe r3)
    SEQI r3, 3
    JZ r3, sil_no
    LI r6, 0
    MOV r7, r2
    SEQI r7, OP_SLTI
    JNZ r7, sil_ki
    LI r6, 1
    MOV r7, r2
    SEQI r7, OP_SEQI
    JNZ r7, sil_ki
    LI r6, 0
    MOV r7, r2
    SEQI r7, OP_SLT
    JNZ r7, sil_kr
    LI r6, 1
    MOV r7, r2
    SEQI r7, OP_SEQ
    JNZ r7, sil_kr
    SEQI r2, OP_ANDI            ; impar: ANDI r3, 1
    JZ r2, sil_no
    SEQI r5, 1
    JZ r5, sil_no
    LI r6, 2
    JMP sil_co
sil_kr:
    ST r6, r0, SI_T
    MOV r1, r4
    CALL si_reg
    JZ r1, sil_no
    ST r1, r0, SI_CY
    LD r6, r0, SI_T
    JMP sil_co
sil_ki:
    LUI r7, 8192
    OR r5, r7
    ST r5, r0, SI_CY            ; constante k
sil_co:
    ST r6, r0, SI_CO
    CALL si_w                   ; XORI r3, 1: condicion negada
    MOV r6, r2
    SEQI r6, OP_XORI
    JZ r6, sil_b
    SEQI r3, 3
    JZ r3, sil_b
    SEQI r5, 1
    JZ r5, sil_no
    LI r1, 1
    ST r1, r0, SI_NG
    JMP sil_b2
sil_b:
    LD r1, r0, SI_I             ; esa palabra ya es de la rama "si no"
    ADDI r1, -1
    ST r1, r0, SI_I
sil_b2:
    LD r1, r0, SI_I
    ST r1, r0, SI_B0
sil_j:                          ; el salto de la condicion: JZ r3, +n
    CALL si_w
    MOV r6, r2
    SEQI r6, 255
    JNZ r6, sil_no
    SEQI r2, OP_JZ
    JZ r2, sil_j
    SEQI r3, 3
    JZ r3, sil_no
    LD r1, r0, SI_I
    ADDI r1, -1
    ST r1, r0, SI_J
    LD r2, r0, SI_N
    ADDI r2, -2
    ST r2, r0, SI_S             ; ST r4, cZ es la penultima palabra y RET la ultima
    SUB r2, r1
    ADDI r2, -1                 ; palabras de la rama "si"
    SUB r2, r5
    JNZ r2, sil_no              ; el salto tiene que caer justo en el ST
    LD r1, r0, SI_S
    ST r1, r0, SI_I
    CALL si_w
    MOV r6, r2
    SEQI r6, OP_ST
    JZ r6, sil_no
    SEQI r3, 4
    JZ r3, sil_no
    CALL si_canal
    JZ r1, sil_no
    ANDI r1, 15
    ST r1, r0, SI_Z
    CALL si_w
    SEQI r2, OP_RET
    JZ r2, sil_no
    LD r1, r0, SI_B0            ; rama "si no": corre siempre primero (deja r2 como lo ve la rama "si")
    LD r2, r0, SI_J
    LI r3, SI_EB
    CALL si_expr
    JNZ r1, sil_no
    LD r1, r0, SI_J
    ADDI r1, 1
    LD r2, r0, SI_S
    LI r3, SI_EA
    CALL si_expr
    JNZ r1, sil_no
    LI r1, 0
    POP lr
    RET
sil_no:
    LI r1, 1
    POP lr
    RET

SI_OPT:     .word 255, 255, 255, 255, 0, 1, 2, 5, 6, 7, 8, 9, 4, 10, 11, 3
            .word 16, 18, 21, 22, 23, 24, 25, 20, 26, 27, 19     ; inmediatas: simbolo + 16

si_expr:                        ; palabras [r1, r2) que calculan r4 -> bufer r3; r1 = 0 si se pudo leer
    PUSH lr
    ST r1, r0, SI_I
    ST r2, r0, SI_E1
    ST r3, r0, SI_BF
    ST r0, r3, 1                ; pasos = 0
    CALL si_w                   ; base: LI r4, k | MOV r4, r1 | r2
    MOV r6, r2
    SEQI r6, 255                ; (no hay palabra: el rango esta vacio)
    JNZ r6, sie_no
    SEQI r3, 4
    JZ r3, sie_no
    MOV r6, r2
    SEQI r6, OP_LI
    JZ r6, sie_mv
    LUI r6, 8192
    OR r5, r6
    LD r6, r0, SI_BF
    ST r5, r6, 0
    LD r1, r0, SI_I             ; una constante va sola
    LD r2, r0, SI_E1
    SUB r1, r2
    JNZ r1, sie_no
    POP lr
    RET
sie_mv:
    SEQI r2, OP_MOV
    JZ r2, sie_no
    MOV r1, r4
    CALL si_reg
    JZ r1, sie_no
    LD r6, r0, SI_BF
    ST r1, r6, 0
sie_l:
    LD r1, r0, SI_I
    LD r2, r0, SI_E1
    SUB r1, r2
    JZ r1, sie_ok
    CALL si_w
    MOV r6, r2
    SEQI r6, OP_LI
    JZ r6, sie_op
    SEQI r3, 2                  ; LI r2, k: constante para el paso que sigue
    JZ r3, sie_no
    LUI r6, 8192
    OR r5, r6
    ST r5, r0, SI_M2
    JMP sie_l
sie_op:
    SEQI r3, 4                  ; los pasos escriben r4
    JZ r3, sie_no
    MOV r1, r2
    SLTI r1, 27
    JZ r1, sie_no
    LD r1, r2, SI_OPT
    MOV r6, r1
    SEQI r6, 255
    JNZ r6, sie_no
    MOV r6, r1
    SLTI r6, 16
    JNZ r6, sie_r
    ADDI r1, -16                ; inmediata: el operando es la constante
    JNZ r1, sie_i
    MOV r6, r5                  ; ADDI con signo: negativa = resta
    SLTI r6, 32768
    JNZ r6, sie_i
    LI r1, 1
    LI r6, 0
    SUB r6, r5
    ANDI r6, 65535
    MOV r5, r6
sie_i:
    LUI r6, 8192
    OR r5, r6
    JMP sie_st
sie_r:                          ; de registro: el operando es lo que tiene r1 o r2
    ST r1, r0, SI_T
    MOV r1, r4
    CALL si_reg
    JZ r1, sie_no
    MOV r5, r1
    LD r1, r0, SI_T
sie_st:
    CALL si_paso
    JNZ r1, sie_no
    JMP sie_l
sie_ok:
    LI r1, 0
    POP lr
    RET
sie_no:
    LI r1, 1
    POP lr
    RET

si_paso:                        ; r1 = simbolo, r5 = operando -> al bufer SI_BF, simplificado; r1 = 0 (1 si no entra)
    LUI r6, 32768
    AND r6, r5
    JNZ r6, sip_v               ; operando variable
    LIW r6, 0x1FFFFFFF
    MOV r7, r5
    AND r7, r6                  ; r7 = la constante
    MOV r6, r1
    SEQI r6, 8                  ; << k  ->  *2^k
    JZ r6, sip_1
    MOV r6, r7
    SLTI r6, 16
    JZ r6, sip_no
    LI r6, 1
    SHL r6, r7
    MOV r7, r6
    LI r1, 2
    JMP sip_k
sip_1:
    MOV r6, r1
    SEQI r6, 9                  ; >> k  ->  /2^k
    JZ r6, sip_2
    MOV r6, r7
    SLTI r6, 16
    JZ r6, sip_no
    LI r6, 1
    SHL r6, r7
    MOV r7, r6
    LI r1, 3
    JMP sip_k
sip_2:
    MOV r6, r1
    SEQI r6, 5                  ; and (2^k - 1)  ->  mod 2^k
    JZ r6, sip_k
    JZ r7, sip_k
    MOV r6, r7
    ADDI r6, 1
    AND r6, r7
    JNZ r6, sip_k
    ADDI r7, 1
    LI r1, 4
sip_k:                          ; r1 = simbolo, r7 = constante
    MOV r6, r1
    SLTI r6, 2
    JZ r6, sip_k1
    JZ r7, sip_si               ; + 0 / - 0
    JMP sip_f
sip_k1:
    MOV r6, r1
    SLTI r6, 4
    JZ r6, sip_cte
    MOV r6, r7
    SEQI r6, 1
    JNZ r6, sip_si              ; * 1 / / 1
    JMP sip_cte
sip_f:                          ; dos sumas de constantes seguidas se juntan
    LD r2, r0, SI_BF
    LD r3, r2, 1
    JZ r3, sip_cte
    ADD r3, r2                  ; r3 + 1 = simbolo anterior, r3 + 5 = su operando
    LD r4, r3, 1
    MOV r6, r4
    SLTI r6, 2
    JZ r6, sip_cte
    LD r6, r3, 5
    LUI r2, 32768
    AND r2, r6
    JNZ r2, sip_cte
    LIW r2, 0x1FFFFFFF
    AND r6, r2
    JZ r4, sip_f1
    LI r2, 0
    SUB r2, r6
    MOV r6, r2
sip_f1:
    JZ r1, sip_f2
    SUB r6, r7
    JMP sip_f3
sip_f2:
    ADD r6, r7
sip_f3:                         ; r6 = la suma con signo
    LD r2, r0, SI_BF
    JNZ r6, sip_f4
    LD r4, r2, 1                ; da 0: se borra el paso anterior
    ADDI r4, -1
    ST r4, r2, 1
    JMP sip_si
sip_f4:
    LI r4, 0
    MOV r7, r6
    SHRI r7, 31
    JZ r7, sip_f5
    LI r4, 1
    LI r7, 0
    SUB r7, r6
    MOV r6, r7
sip_f5:
    ST r4, r3, 1
    LUI r7, 8192
    OR r6, r7
    ST r6, r3, 5
    JMP sip_si
sip_cte:
    LUI r6, 8192
    OR r7, r6
    MOV r5, r7
    JMP sip_ag
sip_v:                          ; "x and x" / "x or x" como primer paso no hacen nada
    MOV r6, r1
    ADDI r6, -5
    SLTI r6, 2
    JZ r6, sip_ag
    LD r2, r0, SI_BF
    LD r3, r2, 1
    JNZ r3, sip_ag
    LD r3, r2, 0
    SUB r3, r5
    JZ r3, sip_si
sip_ag:
    LD r2, r0, SI_BF
    LD r3, r2, 1
    MOV r4, r3
    SLTI r4, 4
    JZ r4, sip_no
    ADD r3, r2
    ST r1, r3, 2
    ST r5, r3, 6
    LD r3, r2, 1
    ADDI r3, 1
    ST r3, r2, 1
sip_si:
    LI r1, 0
    RET
sip_no:
    LI r1, 1
    RET

si_compat:                      ; r4 = simbolo anterior, r5 = simbolo -> r6 = 1 si no hacen falta parentesis
    LI r6, 0
    MOV r7, r5
    SLTI r7, 2
    JZ r7, sco_m
    MOV r6, r4                  ; + o -: sin parentesis si antes hay + - * /
    SLTI r6, 4
    RET
sco_m:
    MOV r7, r5
    SLTI r7, 4
    JZ r7, sco_f                ; mod, and, ...: siempre con parentesis
    MOV r6, r4                  ; * o /: sin parentesis si antes hay * o /
    ADDI r6, -2
    SLTI r6, 2
sco_f:
    RET

si_pop:                         ; r1 = operando: variable (a, b, c o cN) o constante
    PUSH lr
    LUI r2, 32768
    AND r2, r1
    JNZ r2, sio_v
    LIW r2, 0x1FFFFFFF
    AND r1, r2
    CALL putn
    POP lr
    RET
sio_v:
    ANDI r1, 15
    MOV r2, r1
    SLTI r2, 3
    JZ r2, sio_c
    LD r2, r0, SI_VN
    ADD r1, r2
    ADDI r1, 97
    CALL putc
    POP lr
    RET
sio_c:
    ST r1, r0, SI_T2
    LI r1, 99
    CALL putc
    LD r1, r0, SI_T2
    CALL putn
    POP lr
    RET

si_pexpr:                       ; r1 = bufer -> imprime la expresion (parentesis segun la precedencia)
    PUSH lr
    ST r1, r0, SI_BF
    LI r1, 0
    LI r2, 1
sipe_c:                         ; cuantos parentesis se abren al principio
    LD r3, r0, SI_BF
    LD r4, r3, 1
    MOV r5, r2
    SLT r5, r4
    JZ r5, sipe_a
    ADD r3, r2
    LD r4, r3, 1
    LD r5, r3, 2
    CALL si_compat
    JNZ r6, sipe_n
    ADDI r1, 1
sipe_n:
    ADDI r2, 1
    JMP sipe_c
sipe_a:
    ST r1, r0, SI_T
sipe_o:
    LD r1, r0, SI_T
    JZ r1, sipe_b
    ADDI r1, -1
    ST r1, r0, SI_T
    LI r1, 40
    CALL putc
    JMP sipe_o
sipe_b:
    LD r1, r0, SI_BF
    LD r1, r1, 0
    CALL si_pop
    ST r0, r0, SI_K
sipe_l:
    LD r2, r0, SI_K
    LD r3, r0, SI_BF
    LD r4, r3, 1
    MOV r5, r2
    SLT r5, r4
    JZ r5, sipe_f
    JZ r2, sipe_s
    ADD r3, r2
    LD r4, r3, 1
    LD r5, r3, 2
    CALL si_compat
    JNZ r6, sipe_s
    LI r1, 41
    CALL putc
sipe_s:
    LD r2, r0, SI_K
    LD r3, r0, SI_BF
    ADD r3, r2
    LD r1, r3, 2
    LD r1, r1, SI_SYM
    CALL puts
    LD r2, r0, SI_K
    LD r3, r0, SI_BF
    ADD r3, r2
    LD r1, r3, 6
    CALL si_pop
    LD r1, r0, SI_K
    ADDI r1, 1
    ST r1, r0, SI_K
    JMP sipe_l
sipe_f:
    POP lr
    RET

si_dest:                        ; "y" si es c7 y despues no hay mas modulos (salvo el tope); si no "cN"
    PUSH lr
    LD r1, r0, SI_Z
    SEQI r1, 7
    JZ r1, sid_c
    LD r2, r0, V_TMP
sid_l:
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, NSLOT
    JZ r1, sid_y
    LD r1, r2, P_EST
    JZ r1, sid_l
    LD r1, r0, CL_ON
    JZ r1, sid_c
    SHRI r1, 2
    SUB r1, r2
    JZ r1, sid_l
sid_c:
    LI r1, 99
    CALL putc
    LD r1, r0, SI_Z
    CALL putn
    POP lr
    RET
sid_y:
    LI r1, 121
    CALL putc
    POP lr
    RET

imprimir_si:                    ; (continua dentro de imprimir_modulo) si/entonces leido por si_leer
    CALL put_prefijo
    LI r1, s47_si
    CALL puts
    LD r1, r0, SI_CX
    CALL si_pop
    LD r2, r0, SI_CO
    SEQI r2, 2
    JZ r2, isi_c
    LI r1, s47_imp
    LD r2, r0, SI_NG
    JZ r2, isi_p
    LI r1, s47_par
isi_p:
    CALL puts
    JMP isi_r
isi_c:
    LD r2, r0, SI_CO
    LD r3, r0, SI_NG
    SHLI r3, 1
    OR r2, r3                   ; 0 <, 1 =, 2 >=, 3 no es
    LD r1, r2, SI_CMP
    CALL puts
    LD r1, r0, SI_CY
    CALL si_pop
isi_r:
    LI r1, s47_dp
    CALL puts
    CALL si_dest
    LI r1, s47_eq
    CALL puts
    LI r1, SI_EA
    CALL si_pexpr
    LI r1, s47_sino
    CALL puts
    CALL si_dest
    LI r1, s47_eq
    CALL puts
    LI r1, SI_EB
    CALL si_pexpr
    CALL putnl
    POP lr
    RET

SI_SYM:     .word str_drp, str_drn, s47_por, s47_div, s47_mod, s47_and, s47_or, s47_xor, s47_shl, s47_shr, s47_lt, s47_eq
SI_CMP:     .word s47_lt, s47_eq, s47_ge, s47_noes
s47_por:    .str "*"
s47_div:    .str "/"
s47_mod:    .str " mod "
s47_and:    .str " and "
s47_or:     .str " or "
s47_xor:    .str " xor "
s47_shl:    .str " << "
s47_shr:    .str " >> "
s47_lt:     .str " < "
s47_eq:     .str " = "
s47_ge:     .str " >= "
s47_noes:   .str " no es "
s47_si:     .str "si "
s47_imp:    .str " es impar"
s47_par:    .str " es par"
s47_sino:   .str "; si no: "
s47_dp:     .str ": "

; ---------------------------------------------------------------------
;  A. resumen polinomico
; ---------------------------------------------------------------------
tk_resumen:                     ; r1 = entradas: si la cadena instalada es un polinomio, "   en resumen: y = ..."
    PUSH lr
    ST r1, r0, RZ_N
    LD r2, r0, DR_SHOW
    JZ r2, trs_a
    LD r2, r0, CL_ON
    JZ r2, trs_x                ; la regla deducida ya se mostro como formula
trs_a:
    LI r2, 255
    ST r2, r0, RZ_T
    ST r2, r0, RZ_SL            ; tk48: sin selector final
    LI r2, 7
    ST r2, r0, RZ_CH            ; tk48: el canal que se analiza
    LD r2, r0, CL_ON
    JZ r2, trs_g
    SHRI r2, 2
    ST r2, r0, RZ_T
    LD r3, r2, P_EST
    ST r3, r0, RZ_TE
    ST r0, r2, P_EST            ; el tope no entra en el polinomio (se agrega al mostrar)
trs_g:
    CALL rz_sel                 ; tk48: ¿termina en un selector max/min(cX, cY)? -> se apaga y se analizan cX y cY
    CALL rz_uno
    JNZ r1, trs_r
    LD r1, r0, RZ_SL
    SEQI r1, 255
    JNZ r1, trs_i
    LI r1, RZ_C                 ; tk48: el polinomio de cX queda en RZ_CX y se analiza cY
    LI r2, RZ_CX
    LI r3, 11
    CALL copiar
    LD r1, r0, RZ_CY
    ST r1, r0, RZ_CH
    CALL rz_uno
    JNZ r1, trs_r
trs_i:
    CALL trs_rest
    CALL rz_imprimir
    JMP trs_x
trs_r:
    CALL trs_rest
trs_x:
    POP lr
    RET
trs_rest:                       ; vuelve a encender el slot del tope y el del selector (si los habia): en todos los caminos
    LD r2, r0, RZ_T
    SEQI r2, 255
    JNZ r2, trs_rf
    LD r2, r0, RZ_T
    LD r3, r0, RZ_TE
    ST r3, r2, P_EST
trs_rf:
    LD r2, r0, RZ_SL            ; tk48
    SEQI r2, 255
    JNZ r2, trs_rg
    LD r2, r0, RZ_SL
    LD r3, r0, RZ_SE
    ST r3, r2, P_EST
trs_rg:
    RET

RZ_OPS:     .word rzg_f, rzg_li, rzg_li, rzg_mov, rzg_add, rzg_add, rzg_mul, rzg_and, rzg_orx, rzg_orx, rzg_shl, rzg_oth
            .word rzg_oth, rzg_oth, rzg_oth, rzg_oth, rzg_addi, rzg_muli, rzg_andi, rzg_orxi, rzg_orxi, rzg_w, rzg_imm, rzg_imm
            .word rzg_imm, rzg_imm, rzg_imm, rzg_ld, rzg_st, rzg_f, rzg_f, rzg_f, rzg_f, rzg_f, rzg_sn, rzg_f

rz_grado:                       ; -> r1 = grado de c7 como polinomio de las entradas (9 o mas: no es un polinomio)
    PUSH lr                     ; (en RZ_DC / RZ_DR: 0 = exactamente 0, 1 = constante, g + 1 = grado g, 99 = no se sabe)
    LI r2, 8
rzg_c:                          ; canales: entradas grado 1, los demas valen 0 (se limpian antes de correr)
    ADDI r2, -1
    LD r3, r0, RZ_N
    MOV r1, r2
    SLT r1, r3
    SHLI r1, 1
    ST r1, r2, RZ_DC
    JNZ r2, rzg_c
    ST r0, r0, RZ_S
rzg_s:
    LD r1, r0, RZ_S
    LD r2, r1, P_EST
    JZ r2, rzg_sn
    LI r2, 99                   ; registros: no se sabe que tienen al empezar cada modulo
    LI r3, 16
rzg_r:
    ADDI r3, -1
    ST r2, r3, RZ_DR
    JNZ r3, rzg_r
    MOV r2, r1
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, RZ_W
    LD r3, r1, P_NC
    ADD r3, r2
    ST r3, r0, RZ_E
rzg_w:
    ST r0, r0, RZ_DR            ; r0 = 0
    LD r1, r0, RZ_W
    LD r2, r0, RZ_E
    MOV r3, r1
    SLT r3, r2
    JZ r3, rzg_sn
    LD r5, r1, 0
    ADDI r1, 1
    ST r1, r0, RZ_W
    MOV r2, r5
    SHRI r2, 24
    MOV r3, r5
    SHRI r3, 20
    ANDI r3, 15
    MOV r4, r5
    SHRI r4, 16
    ANDI r4, 15
    ANDI r5, 65535
    LD r6, r3, RZ_DR            ; rd
    LD r7, r4, RZ_DR            ; rs
    MOV r1, r2
    SLTI r1, 36
    JZ r1, rzg_f
    LD r1, r2, RZ_OPS
    JR r1
rzg_li:                         ; LI, LUI: 0 o constante
    SEQI r5, 0
    XORI r5, 1
    ST r5, r3, RZ_DR
    JMP rzg_w
rzg_mov:
    ST r7, r3, RZ_DR
    JMP rzg_w
rzg_add:                        ; ADD, SUB: el mayor
    MOV r1, r6
    SLT r1, r7
    JZ r1, rzg_w
    ST r7, r3, RZ_DR
    JMP rzg_w
rzg_mul:                        ; MUL: por 0 da 0; si no, los grados se suman
    JZ r6, rzg_w
    JZ r7, rzg_z
    ADD r6, r7
    ADDI r6, -1
    ST r6, r3, RZ_DR
    JMP rzg_w
rzg_z:
    ST r0, r3, RZ_DR
    JMP rzg_w
rzg_orx:                        ; OR, XOR: con 0 queda el otro; entre constantes, constante
    JZ r7, rzg_w
    JNZ r6, rzg_k2
    ST r7, r3, RZ_DR
    JMP rzg_w
rzg_and:                        ; AND: con 0 da 0; entre constantes, constante
    JZ r6, rzg_w
    JZ r7, rzg_z
rzg_k2:
    MOV r1, r6
    SLTI r1, 2
    JZ r1, rzg_f
rzg_oth:                        ; SHR, MOD, SLT, SEQ, DIV: solo entre constantes
    MOV r1, r6
    SLTI r1, 2
    JZ r1, rzg_f
    MOV r1, r7
    SLTI r1, 2
    JZ r1, rzg_f
rzg_1:
    LI r1, 1
    ST r1, r3, RZ_DR
    JMP rzg_w
rzg_shl:                        ; SHL: desplazamiento constante = por 2^k
    MOV r1, r7
    SLTI r1, 2
    JZ r1, rzg_f
    JMP rzg_w
rzg_addi:
    JNZ r6, rzg_w
    JMP rzg_li                  ; 0 + k
rzg_muli:
    JNZ r5, rzg_w
    JMP rzg_z                   ; por 0
rzg_orxi:                       ; ORI, XORI
    JZ r5, rzg_w
    JZ r6, rzg_li
    JMP rzg_imm
rzg_andi:
    JZ r5, rzg_z
    MOV r1, r6
    SLTI r1, 2
    JZ r1, rzg_f
    JMP rzg_w
rzg_imm:                        ; SHRI, MODI, SLTI, SEQI, DIVI: solo sobre una constante
    MOV r1, r6
    SLTI r1, 2
    JZ r1, rzg_f
    JMP rzg_1
rzg_ld:
    JNZ r4, rzg_f
    ADDI r5, 0-CH
    MOV r1, r5
    SLTI r1, 8
    JZ r1, rzg_f
    LD r1, r5, RZ_DC
    ST r1, r3, RZ_DR
    JMP rzg_w
rzg_st:
    JNZ r4, rzg_f
    ADDI r5, 0-CH
    MOV r1, r5
    SLTI r1, 8
    JZ r1, rzg_f
    ST r6, r5, RZ_DC
    JMP rzg_w
rzg_sn:                         ; RET o fin del modulo: el slot que sigue
    LD r1, r0, RZ_S
    ADDI r1, 1
    ST r1, r0, RZ_S
    SLTI r1, NSLOT
    JNZ r1, rzg_s
    LD r2, r0, RZ_CH            ; tk48: el canal que se analiza
    LD r1, r2, RZ_DC
    JZ r1, rzg_x
    ADDI r1, -1
rzg_x:
    POP lr
    RET
rzg_f:
    LI r1, 99
    POP lr
    RET

rz_cero:
    ST r0, r0, RZ_X
    ST r0, r0, RZ_X+1
    ST r0, r0, RZ_X+2
    RET

rz_run:                         ; RZ_X -> r1 = c7 de la cadena (los demas canales en 0, como al evaluar)
    PUSH lr
    LI r2, 0
    LI r4, 8
rzr_z:
    ST r2, r4, CH-1
    ADDI r4, -1
    JNZ r4, rzr_z
    LD r3, r0, RZ_N
rzr_c:
    ADDI r3, -1
    LD r4, r3, RZ_X
    ST r4, r3, CH
    JNZ r3, rzr_c
    CALL correr_cadena
    LD r2, r0, RZ_CH            ; tk48: el canal que se analiza
    LD r1, r2, CH
    POP lr
    RET

RZ_QD:      .word 1, 4, 6       ; donde va q_ii en RZ_C

rz_coef:                        ; sondea la cadena -> coeficientes en RZ_C; r1 = 0 si todo cierra
    PUSH lr
    LI r1, 11
rzc_z:
    ADDI r1, -1
    ST r0, r1, RZ_C
    JNZ r1, rzc_z
    CALL rz_cero
    CALL rz_run
    ST r1, r0, RZ_F0
    ST r0, r0, RZ_I
rzc_i:                          ; f(e_i), f(2 e_i)
    CALL rz_cero
    LD r2, r0, RZ_I
    LI r1, 1
    ST r1, r2, RZ_X
    CALL rz_run
    LD r2, r0, RZ_I
    ST r1, r2, RZ_F1
    CALL rz_cero
    LD r2, r0, RZ_I
    LI r1, 2
    ST r1, r2, RZ_X
    CALL rz_run
    LD r2, r0, RZ_I
    ST r1, r2, RZ_F2
    LD r1, r0, RZ_I
    ADDI r1, 1
    ST r1, r0, RZ_I
    LD r2, r0, RZ_N
    SLT r1, r2
    JNZ r1, rzc_i
    LD r1, r0, RZ_N             ; f(e_i + e_j)
    SLTI r1, 2
    JNZ r1, rzc_3
    CALL rz_cero
    LI r1, 1
    ST r1, r0, RZ_X
    ST r1, r0, RZ_X+1
    CALL rz_run
    ST r1, r0, RZ_FP
    LD r1, r0, RZ_N
    SLTI r1, 3
    JNZ r1, rzc_3
    CALL rz_cero
    LI r1, 1
    ST r1, r0, RZ_X
    ST r1, r0, RZ_X+2
    CALL rz_run
    ST r1, r0, RZ_FP+1
    CALL rz_cero
    LI r1, 1
    ST r1, r0, RZ_X+1
    ST r1, r0, RZ_X+2
    CALL rz_run
    ST r1, r0, RZ_FP+2
rzc_3:                          ; grado 3 (una entrada): c3 = (f3 - 3 f2 + 3 f1 - f0) / 6
    LD r1, r0, RZ_G
    SEQI r1, 3
    JZ r1, rzc_q
    CALL rz_cero
    LI r1, 3
    ST r1, r0, RZ_X
    CALL rz_run
    LD r2, r0, RZ_F2
    MULI r2, 3
    SUB r1, r2
    LD r2, r0, RZ_F1
    MULI r2, 3
    ADD r1, r2
    LD r2, r0, RZ_F0
    SUB r1, r2
    LI r2, 6
    CALL pd_sdiv
    JNZ r4, rzc_no
    ST r1, r0, RZ_C
rzc_q:                          ; q_ii = (f2 - 2 f1 + f0) / 2 - 3 c3 ; l_i = f1 - f0 - q_ii - c3
    ST r0, r0, RZ_I
rzc_qi:
    LD r3, r0, RZ_I
    LD r1, r3, RZ_F2
    LD r2, r3, RZ_F1
    SHLI r2, 1
    SUB r1, r2
    LD r2, r0, RZ_F0
    ADD r1, r2
    LI r2, 2
    CALL pd_sdiv
    JNZ r4, rzc_no
    LD r2, r0, RZ_C
    MULI r2, 3
    SUB r1, r2
    LD r3, r0, RZ_I
    LD r2, r3, RZ_QD
    ST r1, r2, RZ_C
    LD r2, r3, RZ_F1
    LD r4, r0, RZ_F0
    SUB r2, r4
    SUB r2, r1
    LD r4, r0, RZ_C
    SUB r2, r4
    ST r2, r3, RZ_C+7
    LD r1, r0, RZ_I
    ADDI r1, 1
    ST r1, r0, RZ_I
    LD r2, r0, RZ_N
    SLT r1, r2
    JNZ r1, rzc_qi
    LD r1, r0, RZ_N             ; q_ij = f(e_i + e_j) - f1_i - f1_j + f0
    SLTI r1, 2
    JNZ r1, rzc_k
    LD r1, r0, RZ_FP
    LD r2, r0, RZ_F1
    SUB r1, r2
    LD r2, r0, RZ_F1+1
    SUB r1, r2
    LD r2, r0, RZ_F0
    ADD r1, r2
    ST r1, r0, RZ_C+2
    LD r1, r0, RZ_N
    SLTI r1, 3
    JNZ r1, rzc_k
    LD r1, r0, RZ_FP+1
    LD r2, r0, RZ_F1
    SUB r1, r2
    LD r2, r0, RZ_F1+2
    SUB r1, r2
    LD r2, r0, RZ_F0
    ADD r1, r2
    ST r1, r0, RZ_C+3
    LD r1, r0, RZ_FP+2
    LD r2, r0, RZ_F1+1
    SUB r1, r2
    LD r2, r0, RZ_F1+2
    SUB r1, r2
    LD r2, r0, RZ_F0
    ADD r1, r2
    ST r1, r0, RZ_C+5
rzc_k:
    LD r1, r0, RZ_F0
    ST r1, r0, RZ_C+10
    CALL rz_cero                ; comprobacion en (3,5,7) y (6,2,4)
    LI r1, 3
    ST r1, r0, RZ_X
    LI r1, 5
    ST r1, r0, RZ_X+1
    LI r1, 7
    ST r1, r0, RZ_X+2
    CALL rz_chk
    JNZ r1, rzc_no
    LI r1, 6
    ST r1, r0, RZ_X
    LI r1, 2
    ST r1, r0, RZ_X+1
    LI r1, 4
    ST r1, r0, RZ_X+2
    CALL rz_chk
    JNZ r1, rzc_no
    LI r1, 0
    POP lr
    RET
rzc_no:
    LI r1, 1
    POP lr
    RET

rz_chk:                         ; -> r1 = 0 si el polinomio da lo mismo que la cadena en RZ_X
    PUSH lr
    CALL rz_run
    ST r1, r0, RZ_V
    LD r1, r0, RZ_C+10
    LD r2, r0, RZ_X
    LD r3, r0, RZ_X+1
    LD r4, r0, RZ_X+2
    LD r5, r0, RZ_C+7
    MUL r5, r2
    ADD r1, r5
    LD r5, r0, RZ_C+8
    MUL r5, r3
    ADD r1, r5
    LD r5, r0, RZ_C+9
    MUL r5, r4
    ADD r1, r5
    MOV r5, r2
    MUL r5, r2
    LD r6, r0, RZ_C+1
    MUL r6, r5
    ADD r1, r6
    MUL r5, r2
    LD r6, r0, RZ_C
    MUL r6, r5
    ADD r1, r6
    MOV r5, r2
    MUL r5, r3
    LD r6, r0, RZ_C+2
    MUL r6, r5
    ADD r1, r6
    MOV r5, r2
    MUL r5, r4
    LD r6, r0, RZ_C+3
    MUL r6, r5
    ADD r1, r6
    MOV r5, r3
    MUL r5, r3
    LD r6, r0, RZ_C+4
    MUL r6, r5
    ADD r1, r6
    MOV r5, r3
    MUL r5, r4
    LD r6, r0, RZ_C+5
    MUL r6, r5
    ADD r1, r6
    MOV r5, r4
    MUL r5, r4
    LD r6, r0, RZ_C+6
    MUL r6, r5
    ADD r1, r6
    LD r2, r0, RZ_V
    SUB r1, r2
    POP lr
    RET

RZ_TT:      .word 3, 2, 258, 514, 274, 530, 546, 1, 17, 33, 0   ; variables de cada termino: cantidad + v1<<4 + v2<<8 + v3<<12

rz_imprimir:
    PUSH lr
    LI r1, str_rz1
    CALL puts
    LD r2, r0, CL_ON            ; el corte va alrededor: tope min( ; piso max( ; los dos (tk48) min(max(
    JZ r2, rzi_a
    ANDI r2, 3
    SEQI r2, 2
    LI r1, str_rzmx
    JNZ r2, rzi_m
    LI r1, str_rzmn
    CALL puts
    LD r2, r0, CL_ON
    ANDI r2, 3
    SEQI r2, 3
    JZ r2, rzi_a
    LI r1, str_rzmx
rzi_m:
    CALL puts
rzi_a:
    LI r1, RZ_C
    ST r1, r0, RZ_B
    LD r1, r0, RZ_SL            ; tk48: con selector final, max(PX, PY) / min(PX, PY)
    SEQI r1, 255
    JNZ r1, rzi_p
    LI r1, str_rzmx
    LD r2, r0, RZ_EP
    JZ r2, rzi_s0
    LI r1, str_rzmn
rzi_s0:
    CALL puts
    LI r1, RZ_CX
    ST r1, r0, RZ_B
    CALL rz_poli
    LI r1, str_coma
    CALL puts
    LI r1, RZ_C
    ST r1, r0, RZ_B
    CALL rz_poli
    LI r1, 41
    CALL putc
    JMP rzi_t
rzi_p:
    CALL rz_poli
rzi_t:
    LD r1, r0, CL_ON
    JZ r1, rzi_nl
    LI r1, str_coma
    CALL puts
    LD r1, r0, CL_ON
    ANDI r1, 3
    SEQI r1, 3
    JZ r1, rzi_k
    CALL cl_lohi                ; tk48: ", lo), hi)"
    JMP rzi_c
rzi_k:
    LD r1, r0, CL_K
    CALL putn
rzi_c:
    LI r1, 41
    CALL putc
rzi_nl:
    CALL putnl
    POP lr
    RET

rz_mono:                        ; las variables del termino RZ_I: "a*b"
    PUSH lr
    LD r3, r0, RZ_I
    LD r1, r3, RZ_TT
    ST r1, r0, RZ_J
    ANDI r1, 15
    ST r1, r0, RZ_S
rzm_l:
    LD r1, r0, RZ_J
    SHRI r1, 4
    ST r1, r0, RZ_J
    ANDI r1, 15
    LD r2, r0, SI_VN
    ADD r1, r2
    ADDI r1, 97
    CALL putc
    LD r1, r0, RZ_S
    ADDI r1, -1
    ST r1, r0, RZ_S
    JZ r1, rzm_f
    LI r1, 42
    CALL putc
    JMP rzm_l
rzm_f:
    POP lr
    RET

str_rz1:    .str "   en resumen: y = "
str_rzmn:   .str "min("
str_rzmx:   .str "max("

; =====================================================================
;  tk48: MAXIMO / MINIMO DE DOS PASOS, TOPE Y PISO A LA VEZ, AVISO DE MEMORIA LLENA
;  A. Al final de tk_dos (solo en la pasada con constantes 0..15 y solo si nada mas salio):
;     y = max(V[I], V[J]) o min(V[I], V[J]) (sin signo, como los selectores), con V = los pasos
;     simples de td_build y J > I. Se instala  c6 = V[J] ; c7 = V[I] ; selector (cand_selector)
;     y pasa por verificar, evaluar y validar_prueba. td_alu y ALUOPS no cambian (td_mm aparte).
;  B. tk_tope: si la salida mayor (hi) y la menor (lo) del entrenamiento se repiten (>= 2 cada una)
;     y quedan >= 5 ejemplos en el medio con >= 4 salidas distintas, se busca E con los del medio
;     (la misma busqueda interna liviana) y se prueba tope solo, piso solo y los dos (gana el mas
;     simple que valida todo): y = min(max(E, lo), hi) es un modulo de 16 palabras.
;  C. "en resumen": el corte se arma alrededor (min / max / min(max(...))); si el ultimo modulo es
;     un selector max/min(cX, cY) igual al que arma cand_selector, se analizan cX y cY: max(PX, PY).
;  D. rlib_guardar anota cuando la tabla de reglas esta llena y tks_ok lo dice.
; =====================================================================
.equ CL_HI,   0xF1A1            ; (tope y piso) la salida mayor y la menor del entrenamiento
.equ CL_LO,   0xF1A2
.equ CL_V,    0xF1A3            ; variante que se prueba: 1 tope, 2 piso, 3 los dos
.equ RZ_SL,   0xF1A4            ; slot del selector final (255 = no hay) y su estado
.equ RZ_SE,   0xF1A5
.equ RZ_CH,   0xF1A6            ; canal que se analiza (7, o los dos del selector)
.equ RZ_CY,   0xF1A7
.equ RZ_EP,   0xF1A8            ; 0 = max, 1 = min
.equ RZ_B,    0xF1A9            ; coeficientes que se imprimen (RZ_C o RZ_CX)
.equ RZ_CX,   0xF1B0            ; coeficientes del primer canal del selector (11)

; ---- A. maximo / minimo de dos pasos simples
td_maxmin:                      ; -> r1 = 0 si instalo  y = max/min(V[I], V[J])
    PUSH lr
    LI r1, 1
    LD r2, r0, TK_KM
    JZ r2, tdm_x                ; solo en la pasada con constantes 0..15
    LD r1, r0, TD_B             ; la salida del primer ejemplo (td_cond1 y td_deep pisan TD_Y0)
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 4
    ST r1, r0, TD_Y0
    LI r1, 12
    ST r1, r0, TD_PP
tdm_p:
    ST r0, r0, TD_I
tdm_i:
    CALL tk_reloj               ; en el lazo exterior (cuidado 1 de la revision): r1 = 1 si no hay tiempo
    JNZ r1, tdm_x
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_J             ; J > I: max y min son conmutativos y max(E, E) = E
tdm_j:
    LD r1, r0, TD_J
    LD r2, r0, TD_NC
    SLT r1, r2
    JZ r1, tdm_ni
    LD r2, r0, TD_I
    MULI r2, 20
    LD r2, r2, TDT
    LD r3, r0, TD_J
    MULI r3, 20
    LD r3, r3, TDT
    LD r1, r0, TD_PP
    CALL td_mm
    LD r2, r0, TD_Y0
    SUB r1, r2
    JNZ r1, tdm_nx
    CALL tdm_full
    JNZ r1, tdm_nx
    CALL tdm_inst
    JZ r1, tdm_x
tdm_nx:
    LD r1, r0, TD_J
    ADDI r1, 1
    ST r1, r0, TD_J
    JMP tdm_j
tdm_ni:
    LD r1, r0, TD_I
    ADDI r1, 1
    ST r1, r0, TD_I
    LD r2, r0, TD_NC
    SLT r1, r2
    JNZ r1, tdm_i
    LD r1, r0, TD_PP
    ADDI r1, 1
    ST r1, r0, TD_PP
    SLTI r1, 14
    JNZ r1, tdm_p
    LI r1, 1
tdm_x:
    POP lr
    RET

td_mm:                          ; r1 = 12 max / 13 min (sin signo, como el selector), r2 = a, r3 = b -> r1  (usa r1..r4)
    MOV r4, r2
    SLT r4, r3                  ; a < b
    ADDI r1, -12
    XOR r4, r1                  ; 1 = queda b
    MOV r1, r2
    JZ r4, tdmm_f
    MOV r1, r3
tdmm_f:
    RET

tdm_full:                       ; como td_full pero con td_mm: ¿max/min(V[I], V[J]) da la salida en TODOS? -> r1 = 0 si si
    PUSH lr
    LI r1, 1
    ST r1, r0, TD_K
tmf_k:
    LD r1, r0, TD_K
    LD r2, r0, TD_NT
    SLT r1, r2
    JZ r1, tmf_ok
    LD r2, r0, TD_I
    MULI r2, 20
    LD r4, r0, TD_K
    ADD r2, r4
    LD r2, r2, TDT
    LD r3, r0, TD_J
    MULI r3, 20
    ADD r3, r4
    LD r3, r3, TDT
    LD r1, r0, TD_PP
    CALL td_mm
    ST r1, r0, TD_A
    LD r1, r0, TD_K
    CALL td_ex
    LD r2, r0, TD_N
    ADD r1, r2
    LD r1, r1, 0                ; salida esperada
    LD r2, r0, TD_A
    SUB r1, r2
    JNZ r1, tmf_no
    LD r1, r0, TD_K
    ADDI r1, 1
    ST r1, r0, TD_K
    JMP tmf_k
tmf_ok:
    LI r1, 0
    POP lr
    RET
tmf_no:
    LI r1, 1
    POP lr
    RET

tdm_inst:                       ; c6 = V[J] ; c7 = V[I] ; c7 = max/min(c7, c6) y se comprueba -> r1 = 0 si vale
    PUSH lr
    CALL td_limpiar
    LD r1, r0, TD_J
    LD r1, r1, TDD
    LI r2, 0
    LI r3, 1
    CALL td_slot
    LD r1, r0, TD_I
    LD r1, r1, TDD
    LI r2, 1
    LI r3, 0
    CALL td_slot
    ST r0, r0, V_ES             ; selector: fuente c7 (0), operando c6 (codigo 7), orientacion 0 max / 1 min
    LI r1, 7
    ST r1, r0, V_EO
    LD r1, r0, TD_PP
    ADDI r1, -12
    ST r1, r0, V_EP2
    CALL cand_selector
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar              ; td_put5 no verifica: se verifica antes
    JNZ r1, tmi_no
    LI r2, 2
    CALL td_put5
    ST r0, r0, V_DOS
    CALL evaluar
    JNZ r1, tmi_no
    CALL validar_prueba
    JNZ r1, tmi_no
    LI r1, 0
    POP lr
    RET
tmi_no:
    CALL td_limpiar
    LI r1, 1
    POP lr
    RET

; ---- B. tope y piso a la vez
tt_doble:                       ; -> r1 = 0 si instalo un corte con la E hallada con los ejemplos del medio (lo < y < hi)
    PUSH lr
    CALL tk_reloj               ; los mismos guardias que antes de cada busqueda interna del tope (cuidado 2)
    JNZ r1, ttd_x
    LD r1, r0, CLOCK
    LD r2, r0, TK_T0
    SUB r1, r2
    LIW r2, 1300000000
    SLT r1, r2
    XORI r1, 1
    JNZ r1, ttd_x
    LD r6, r0, CZ_MG+2          ; ejemplos de entrenamiento (los reservados no se tocan)
    LD r7, r0, CL_NE
    LI r3, CZ_MG+3
    ADD r3, r7                  ; r3 = &y del ejemplo 0
    LD r4, r3, 0                ; hi
    MOV r5, r4                  ; lo
    MOV r8, r6
ttd_k:
    LD r1, r3, 0
    MOV r2, r4
    SLT r2, r1                  ; hi < y ?
    JZ r2, ttd_k1
    MOV r4, r1
ttd_k1:
    MOV r2, r1
    SLT r2, r5                  ; y < lo ?
    JZ r2, ttd_k2
    MOV r5, r1
ttd_k2:
    ADD r3, r7
    ADDI r8, -1
    JNZ r8, ttd_k
    ST r4, r0, CL_HI
    ST r5, r0, CL_LO
    LI r3, CZ_MG+4              ; los del medio a MGEN (sin reservados); se cuentan los de cada extremo
    LI r5, MGEN+4
    LI r8, 0                    ; en el medio
    LI r10, 0                   ; con y = hi
    LI r11, 0                   ; con y = lo
ttd_c:
    MOV r9, r3
    ADD r9, r7
    LD r9, r9, -1               ; y
    LD r12, r0, CL_HI
    SEQ r12, r9
    ADD r10, r12
    JNZ r12, ttd_cn
    LD r12, r0, CL_LO
    SEQ r12, r9
    ADD r11, r12
    JNZ r12, ttd_cn
    LI r1, 0
ttd_w:
    MOV r2, r3
    ADD r2, r1
    LD r2, r2, 0
    MOV r12, r5
    ADD r12, r1
    ST r2, r12, 0
    ADDI r1, 1
    MOV r2, r1
    SLT r2, r7
    JNZ r2, ttd_w
    ADD r5, r7
    ADDI r8, 1
ttd_cn:
    ADD r3, r7
    ADDI r6, -1
    JNZ r6, ttd_c
    MOV r2, r10
    SLTI r2, 2
    JNZ r2, ttd_no              ; hi repetido
    MOV r2, r11
    SLTI r2, 2
    JNZ r2, ttd_no              ; lo repetido
    MOV r2, r8
    SLTI r2, 5
    JNZ r2, ttd_no              ; >= 5 en el medio
    ST r8, r0, CL_NR
    LI r9, 0                    ; >= 4 salidas distintas en el medio (como el tope de tk46)
    LI r3, MGEN+4
    MOV r10, r8
ttd_d:
    MOV r11, r3
    ADD r11, r7
    LD r11, r11, -1
    LI r12, MGEN+4
ttd_d2:
    MOV r13, r12
    SUB r13, r3
    JZ r13, ttd_dv
    MOV r13, r12
    ADD r13, r7
    LD r13, r13, -1
    SEQ r13, r11
    JNZ r13, ttd_dn
    ADD r12, r7
    JMP ttd_d2
ttd_dv:
    ADDI r9, 1
ttd_dn:
    ADD r3, r7
    ADDI r10, -1
    JNZ r10, ttd_d
    SLTI r9, 4
    JNZ r9, ttd_no
    ST r8, r0, MGEN+2
    ST r0, r0, MGEN+3           ; la busqueda interna no tiene reservados
    LI r1, 0                    ; la misma busqueda interna liviana del tope: una pasada (constantes 0..3), sin tk_dos
    ST r1, r0, TK_KM
    ST r1, r0, TK_HINT
    ST r1, r0, PER_SUG
    ST r1, r0, DR_SHOW
    LI r1, 2
    ST r1, r0, SG_NH
    ST r1, r0, CL_SUB
    CALL tkb_sub
    ST r1, r0, CL_R
    LI r1, CZ_MG                ; vuelve todo ANTES de validar
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LI r1, 1
    ST r1, r0, TK_KM
    LD r1, r0, CL_SNH
    ST r1, r0, SG_NH
    ST r0, r0, TK_HINT
    ST r0, r0, PER_SUG
    ST r0, r0, CL_SUB
    LD r1, r0, CL_R
    JNZ r1, ttd_no              ; no hay E
ttd_pone:                       ; (aj_tp) CL_LO, CL_HI, CL_V ; lr en la pila
    LI r2, NSLOT                ; primer slot libre despues del ultimo activo
ttd_s:
    ADDI r2, -1
    LD r3, r2, P_EST
    JNZ r3, ttd_s1
    JNZ r2, ttd_s
ttd_s1:
    ADDI r2, 1
    MOV r3, r2
    SLTI r3, NSLOT
    JZ r3, ttd_no               ; sin lugar para el corte
    ST r2, r0, CL_R
    LI r1, 1
    ST r1, r0, CL_V
ttd_v:                          ; tope solo, piso solo, los dos: gana el mas simple que valida todo
    CALL ttd_emit
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, ttd_vn
    LD r2, r0, CL_R
    CALL td_put5
    ST r0, r0, V_DOS
    CALL evaluar                ; todo el entrenamiento (los del medio y los dos extremos)
    JNZ r1, ttd_vq
    CALL validar_prueba         ; y los 2 reservados
    JNZ r1, ttd_vq
    LD r1, r0, CL_R
    SHLI r1, 2
    LD r2, r0, CL_V
    OR r1, r2
    ST r1, r0, CL_ON
    LI r1, 0
    JMP ttd_x
ttd_vq:
    LD r2, r0, CL_R             ; se quita el corte
    ST r0, r2, P_EST
ttd_vn:
    LD r1, r0, CL_V
    ADDI r1, 1
    ST r1, r0, CL_V
    SLTI r1, 4
    JNZ r1, ttd_v
ttd_no:                         ; (MGEN puede tener la mision interna)
    LI r1, CZ_MG
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LI r1, 1
ttd_x:
    POP lr
    RET

ttd_emit:                       ; PRO_W = LD r1, c7 [; piso con lo] [; tope con hi] ; ST r1, c7 ; RET   (variante CL_V)
    PUSH lr
    ST r0, r0, PRO_N
    LI r1, ttd_tpl              ; LD r1, c7
    LI r2, 1
    LI r3, 0
    CALL ttd_cp
    LD r1, r0, CL_V
    ANDI r1, 2
    JZ r1, tte_t
    LI r1, ttd_tpl+1            ; piso con signo (lo >= 0): 8 palabras
    LI r2, 8
    LD r3, r0, CL_LO
    CALL ttd_cp
tte_t:
    LD r1, r0, CL_V
    ANDI r1, 1
    JZ r1, tte_f
    LI r1, ttd_tpl+9            ; tope sin signo (despues del piso r1 >= lo >= 0): 5 palabras
    LI r2, 5
    LD r3, r0, CL_HI
    CALL ttd_cp
tte_f:
    LI r1, ttd_tpl+14           ; ST r1, c7 ; RET
    LI r2, 2
    LI r3, 0
    CALL ttd_cp
    LD r1, r0, CL_HI            ; CL_K: tope = hi, piso = lo, los dos = hi + 65536 * lo (los dos <= 59999)
    LD r2, r0, CL_V
    SEQI r2, 2
    JZ r2, tte_k1
    LD r1, r0, CL_LO
tte_k1:
    LD r2, r0, CL_V
    SEQI r2, 3
    JZ r2, tte_k2
    LD r2, r0, CL_LO
    SHLI r2, 16
    OR r1, r2
tte_k2:
    ST r1, r0, CL_K
    POP lr
    RET

ttd_cp:                         ; agrega a PRO_W r2 palabras de la plantilla desde r1; a la primera se le suma r3 (el valor del LI)
    LD r4, r0, PRO_N
    LD r5, r1, 0
    ADD r5, r3
    ST r5, r4, PRO_W
ttc_l:
    ADDI r4, 1
    ADDI r2, -1
    JZ r2, ttc_f
    ADDI r1, 1
    LD r5, r1, 0
    ST r5, r4, PRO_W
    JMP ttc_l
ttc_f:
    ST r4, r0, PRO_N
    RET

ttd_tpl:                        ; plantilla (no se ejecuta): el piso y el tope de tk46 uno detras del otro = 16 palabras
    LD r1, r0, CH+7
    LI r2, 0                    ; piso: y = max(y, lo) con signo
    MOV r3, r1
    SHRI r3, 31
    MOV r4, r1
    SLT r4, r2
    OR r3, r4
    JZ r3, ttp_1
    MOV r1, r2
ttp_1:
    LI r2, 0                    ; tope: y = min(y, hi)
    MOV r3, r1
    SLT r3, r2
    JNZ r3, ttp_2
    MOV r1, r2
ttp_2:
    ST r1, r0, CH+7
    RET

imc_3:                          ; (de im_cl) "tope y piso: y = min(max(y, lo), hi)"
    LI r1, str_cl4
    CALL puts
    CALL cl_lohi
    LI r1, str_cl3
    CALL puts
    POP lr
    RET

cl_lohi:                        ; "lo), hi" con CL_K = hi + 65536 * lo
    PUSH lr
    LD r1, r0, CL_K
    SHRI r1, 16
    CALL putn
    LI r1, 41
    CALL putc
    LI r1, str_coma
    CALL puts
    LD r1, r0, CL_K
    ANDI r1, 65535
    CALL putn
    POP lr
    RET

; ---- C. resumen: el canal que se analiza y el selector final
rz_uno:                         ; -> r1 = 0 si el canal RZ_CH es un polinomio (grado <= 2, o 3 con una entrada) y cierra
    PUSH lr
    CALL rz_grado
    ST r1, r0, RZ_G
    MOV r2, r1
    SLTI r2, 3
    JNZ r2, rzu_p               ; grado <= 2
    SEQI r1, 3
    JZ r1, rzu_no
    LD r1, r0, RZ_N
    SEQI r1, 1
    JZ r1, rzu_no               ; grado 3 solo con una entrada
rzu_p:
    CALL rz_coef
    POP lr
    RET
rzu_no:
    LI r1, 1
    POP lr
    RET

rz_sel:                         ; si el ultimo modulo activo es un selector max/min(cX, cY) -> c7 identico al que arma
    PUSH lr                     ; cand_selector: se apaga (RZ_SL, RZ_SE) y quedan RZ_CH = X, RZ_CY = Y, RZ_EP = 0 max / 1 min
    LI r2, NSLOT                ; (el slot del corte ya esta apagado)
rzs_l:
    ADDI r2, -1
    LD r3, r2, P_EST
    JNZ r3, rzs_s
    JNZ r2, rzs_l
    JMP rzs_x
rzs_s:
    ST r2, r0, RZ_S
    LD r3, r2, P_NC
    SEQI r3, 8
    JZ r3, rzs_x
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, RZ_W
    LD r1, r2, 2                ; MOV r3, r(1 + o): o = 0 max, 1 min
    SHRI r1, 16
    ANDI r1, 15
    ADDI r1, -1
    MOV r3, r1
    SLTI r3, 2
    JZ r3, rzs_x
    ST r1, r0, V_EP2
    ST r1, r0, RZ_EP
    LD r1, r2, 0                ; LD r1, cX
    ANDI r1, 7
    ST r1, r0, RZ_CH
    CALL rzs_cod
    ST r1, r0, V_ES
    LD r2, r0, RZ_W
    LD r1, r2, 1                ; LD r2, cY
    ANDI r1, 7
    ST r1, r0, RZ_CY
    CALL rzs_cod
    ST r1, r0, V_EO
    CALL cand_selector          ; se arma igual y se comparan las 8 palabras
    LD r2, r0, RZ_W
    LI r3, 8
rzs_c:
    ADDI r3, -1
    MOV r4, r2
    ADD r4, r3
    LD r4, r4, 0
    LD r5, r3, PRO_W
    SUB r4, r5
    JNZ r4, rzs_no
    JNZ r3, rzs_c
    LD r2, r0, RZ_S
    ST r2, r0, RZ_SL
    LD r3, r2, P_EST
    ST r3, r0, RZ_SE
    ST r0, r2, P_EST
    JMP rzs_x
rzs_no:
    LI r1, 7                    ; no es un selector de esa forma: se analiza c7 como siempre
    ST r1, r0, RZ_CH
rzs_x:
    POP lr
    RET
rzs_cod:                        ; canal -> codigo de fuente de cand_selector (c7 = 0, cK = K + 1)
    MOV r3, r1
    SEQI r3, 7
    ADDI r1, 1
    JZ r3, rzs_cf
    LI r1, 0
rzs_cf:
    RET

rz_poli:                        ; los coeficientes de RZ_B como polinomio ("0" si son todos 0)
    PUSH lr
    ST r0, r0, RZ_PR
    ST r0, r0, RZ_I
rzi_l:
    LD r3, r0, RZ_I
    LD r1, r0, RZ_B
    ADD r1, r3
    LD r1, r1, 0
    JZ r1, rzi_n
    ST r1, r0, RZ_V
    MOV r4, r1
    SHRI r4, 31                 ; negativo
    LD r2, r0, RZ_PR
    JNZ r2, rzi_s
    JZ r4, rzi_m1
    LI r1, 45
    CALL putc
    JMP rzi_m1
rzi_s:
    LI r1, str_drp
    JZ r4, rzi_s1
    LI r1, str_drn
rzi_s1:
    CALL puts
rzi_m1:
    LD r1, r0, RZ_V             ; el valor absoluto
    MOV r4, r1
    SHRI r4, 31
    JZ r4, rzi_m2
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
rzi_m2:
    ST r1, r0, RZ_V
    LD r3, r0, RZ_I
    LD r2, r3, RZ_TT
    ANDI r2, 15
    JZ r2, rzi_num              ; la constante: siempre el numero
    SEQI r1, 1
    JNZ r1, rzi_mon             ; coeficiente 1: solo las variables
    LD r1, r0, RZ_V
    CALL putn
    LI r1, 42
    CALL putc
rzi_mon:
    CALL rz_mono
    JMP rzi_pr
rzi_num:
    LD r1, r0, RZ_V
    CALL putn
rzi_pr:
    LI r1, 1
    ST r1, r0, RZ_PR
rzi_n:
    LD r1, r0, RZ_I
    ADDI r1, 1
    ST r1, r0, RZ_I
    SLTI r1, 11
    JNZ r1, rzi_l
    LD r1, r0, RZ_PR
    JNZ r1, rzp_f
    LI r1, 48
    CALL putc
rzp_f:
    POP lr
    RET

str_cl4:    .str "tope y piso: y = min(max(y, "

; =====================================================================
;  tk49: LA MEMORIA APRENDE LA FORMA MINIMA EXACTA Y, LLENA, OLVIDA LA MENOS USADA
;  A. Al salir, si la regla confirmada es un polinomio de 1-2 entradas y grado 1..2 sin la plantilla de
;     rlib_guardar (o es una regla deducida), rl_minima busca la cadena mas corta de 1-2 slots de la
;     plantilla (cS OP v -> c7 ; c7 OP v -> c7, OP = ADD/SUB/MUL, v = entrada o constante 1..65535 sacada
;     de los coeficientes) con EXACTAMENTE los mismos coeficientes (grado <= 2 y los mismos valores en
;     0, e_i, 2e_i, e_i+e_j): esa se guarda y la cadena original vuelve (rl_vuelve).
;  B. Las aprendidas (12..17) quedan compactas de la menos reciente a la mas reciente: una repetida pasa
;     al final; con la tabla llena se olvida la 12 y la nueva va a la 17. Las de fabrica no se tocan.
; =====================================================================
.equ RL_FORMA, 0xF1C0           ; 1 = la cadena tenia la plantilla de 1-2 slots (rlib_guardar)
.equ RL_DUP,   0xF1C1           ; 1 = ya estaba
.equ RL_CAMBIO, 0xF1C2          ; 1 = una aprendida repetida paso al final (hay que escribir el disco)
.equ RL_OLVIDO, 0xF1C3          ; 1 = la tabla estaba llena y se olvido la que hacia mas que no se usaba
.equ RM_OK,   0xF1C4            ; 1 = la cadena original esta en RM_BK (rl_vuelve la repone)
.equ RM_F0,   0xF1C5            ; f(0) de la regla
.equ RM_NK,   0xF1C6            ; constantes candidatas
.equ RM_NO,   0xF1C7            ; operandos posibles (entradas + constantes)
.equ RM_DOS,  0xF1C8            ; 0 = un slot, 1 = dos
.equ RM_AS,   0xF1C9            ; slot A: fuente, operacion, operando
.equ RM_AO,   0xF1CA
.equ RM_AP,   0xF1CB
.equ RM_BO,   0xF1CC            ; slot B: operacion, operando (la fuente es c7)
.equ RM_BP,   0xF1CD
.equ RM_T,    0xF1CE
.equ RM_C,    0xF1D0            ; coeficientes de la regla (11)
.equ RM_K,    0xF1E0            ; constantes candidatas (hasta 22)
.equ RM_BK,   0xF200            ; copia de la cadena: 160 palabras desde P_EST

RM_OPS:     .word OP_ADD, OP_SUB, OP_MUL

; ---- A. forma minima exacta
rl_minima:                      ; -> r1 = 0 si quedo instalada una cadena de 1-2 slots de la plantilla con exactamente
    PUSH lr                     ;    el mismo polinomio (la original queda en RM_BK); r1 = 1 si no (la original intacta)
    LD r1, r0, TK_NIN
    ST r1, r0, RZ_N
    ADDI r1, -1
    SLTI r1, 2
    JZ r1, rmi_n1               ; 1 o 2 entradas
    LI r1, 7
    ST r1, r0, RZ_CH
    CALL rz_grado
    ST r1, r0, RZ_G
    ADDI r1, -1
    SLTI r1, 2
    JZ r1, rmi_n1               ; grado 1 o 2
    CALL rz_coef
    JNZ r1, rmi_n1
    LI r1, RZ_C
    LI r2, RM_C
    LI r3, 11
    CALL copiar
    LD r1, r0, RZ_F0
    ST r1, r0, RM_F0
    CALL rm_pool
    LI r1, P_EST                ; la cadena original
    LI r2, RM_BK
    LI r3, 160
    CALL copiar
    LI r1, 1
    ST r1, r0, RM_OK
    ST r0, r0, RM_DOS
rmi_d:
    LD r1, r0, RZ_N             ; fuente: de la ultima entrada a la primera (c1 ADD c0, como las de fabrica)
    ADDI r1, -1
    ST r1, r0, RM_AS
rmi_s:
    ST r0, r0, RM_AO
rmi_o:
    ST r0, r0, RM_AP
rmi_p:
    LD r1, r0, RM_DOS
    JNZ r1, rmi_b
    CALL rm_probar
    JZ r1, rmi_si
    JMP rmi_pn
rmi_b:
    ST r0, r0, RM_BO
rmi_bo:
    ST r0, r0, RM_BP
rmi_bp:
    CALL rm_probar
    JZ r1, rmi_si
    LD r1, r0, RM_BP
    ADDI r1, 1
    ST r1, r0, RM_BP
    LD r2, r0, RM_NO
    SLT r1, r2
    JNZ r1, rmi_bp
    LD r1, r0, RM_BO
    ADDI r1, 1
    ST r1, r0, RM_BO
    SLTI r1, 3
    JNZ r1, rmi_bo
rmi_pn:
    LD r1, r0, RM_AP
    ADDI r1, 1
    ST r1, r0, RM_AP
    LD r2, r0, RM_NO
    SLT r1, r2
    JNZ r1, rmi_p
    LD r1, r0, RM_AO
    ADDI r1, 1
    ST r1, r0, RM_AO
    SLTI r1, 3
    JNZ r1, rmi_o
    LD r1, r0, RM_AS
    JZ r1, rmi_sd
    ADDI r1, -1
    ST r1, r0, RM_AS
    JMP rmi_s
rmi_sd:
    LD r1, r0, RM_DOS
    JNZ r1, rmi_no
    LI r1, 1
    ST r1, r0, RM_DOS
    JMP rmi_d
rmi_si:                         ; verificar cada modulo antes de guardarlo
    LI r1, P_MODS
    LI r2, 5
    CALL verificar
    JNZ r1, rmi_no
    LD r1, r0, RM_DOS
    JZ r1, rmi_ok
    LI r1, P_MODS+16
    LI r2, 5
    CALL verificar
    JNZ r1, rmi_no
rmi_ok:
    LI r1, 0
    POP lr
    RET
rmi_no:
    CALL rl_vuelve
    LI r1, 2                    ; tk52: polinomio de grado 1-2 sin forma de 1-2 pasos
    POP lr
    RET
rmi_n1:
    LI r1, 1
    POP lr
    RET

rm_pool:                        ; constantes candidatas: cada coeficiente v != 0 aporta v y -v si estan en 1..65535
    PUSH lr
    ST r0, r0, RM_NK
    LI r5, 0
rmk_l:
    LD r1, r5, RM_C
    JZ r1, rmk_n
    CALL rmk_add
    LD r1, r5, RM_C
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
    CALL rmk_add
rmk_n:
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, 11
    JNZ r1, rmk_l
    LD r1, r0, RM_NK
    LD r2, r0, RZ_N
    ADD r1, r2
    ST r1, r0, RM_NO
    POP lr
    RET
rmk_add:                        ; r1 = valor: si esta en 1..65535 y no estaba, va a RM_K (usa r1..r4)
    MOV r2, r1
    ADDI r2, -1
    LIW r3, 65535
    SLT r2, r3                  ; 0 <= v-1 < 65535
    JZ r2, rka_x
    LI r3, 0
rka_l:
    LD r4, r0, RM_NK
    MOV r2, r3
    SLT r2, r4
    JZ r2, rka_i
    LD r2, r3, RM_K
    SUB r2, r1
    JZ r2, rka_x                ; ya estaba
    ADDI r3, 1
    JMP rka_l
rka_i:
    LD r4, r0, RM_NK
    ST r1, r4, RM_K
    ADDI r4, 1
    ST r4, r0, RM_NK
rka_x:
    RET

rm_probar:                      ; instala A (y B) -> r1 = 0 si da exactamente los coeficientes de la regla
    PUSH lr
    LI r3, NSLOT
rmp_c:
    ADDI r3, -1
    ST r0, r3, P_EST
    JNZ r3, rmp_c
    LD r2, r0, RM_AS            ; slot A: cS OP operando -> c7
    ADDI r2, CH
    LD r1, r0, RM_AO
    LD r5, r1, RM_OPS
    LD r1, r0, RM_AP
    CALL rm_opnd
    LI r1, P_MODS
    CALL rl_slot
    LI r1, 1
    ST r1, r0, P_EST
    LI r1, 5
    ST r1, r0, P_NC
    LD r1, r0, RM_DOS
    JZ r1, rmp_t
    LI r2, CH+7                 ; slot B: c7 OP operando -> c7
    LD r1, r0, RM_BO
    LD r5, r1, RM_OPS
    LD r1, r0, RM_BP
    CALL rm_opnd
    LI r1, P_MODS+16
    CALL rl_slot
    LI r1, 1
    ST r1, r0, P_EST+1
    LI r1, 5
    ST r1, r0, P_NC+1
rmp_t:
    CALL rz_cero                ; descarte rapido: f(0)
    CALL rz_run
    LD r2, r0, RM_F0
    SUB r1, r2
    JNZ r1, rmp_no
    CALL rz_grado               ; grado <= 2 (a*a*b coincide con a*b en los puntos de sondeo)
    ST r1, r0, RZ_G
    SLTI r1, 3
    JZ r1, rmp_no
    CALL rz_coef
    JNZ r1, rmp_no
    LI r1, RZ_C
    LI r2, RM_C
    LI r3, 11
    CALL iguales
    XORI r1, 1
    POP lr
    RET
rmp_no:
    LI r1, 1
    POP lr
    RET

rm_opnd:                        ; r1 = operando (0..N-1 entrada, N.. constante) -> r3 = OP_LD | OP_LI, r4 = imm (no toca r2 ni r5)
    LD r4, r0, RZ_N
    MOV r3, r1
    SLT r3, r4
    JZ r3, rmo_k
    ADDI r1, CH
    MOV r4, r1
    LI r3, OP_LD
    RET
rmo_k:
    SUB r1, r4
    LD r4, r1, RM_K
    LI r3, OP_LI
    RET

rl_vuelve:                      ; si rl_minima instalo otra cadena, vuelve la original
    LD r1, r0, RM_OK
    JZ r1, rlv_x
    ST r0, r0, RM_OK
    LI r1, RM_BK
    LI r2, P_EST
    LI r3, 160
    JMP copiar
rlv_x:
    RET

rl_mas:                         ; (despues de rlib_guardar en tks_ok) sin la plantilla: la forma minima exacta y se guarda esa
    PUSH lr
    LD r1, r0, RM_OK
    JNZ r1, rlm_v               ; ya estaba instalada (regla deducida)
    LD r1, r0, RL_FORMA
    JNZ r1, rlm_x               ; tenia la plantilla: como siempre
    CALL rl_minima
    JNZ r1, rlm_x
    CALL rlib_guardar
rlm_v:
    CALL rl_vuelve
rlm_x:
    POP lr
    RET

rl_avisos:                      ; (la cuenta no subio) -> r1 = 0 si ya se aviso: olvido una para guardarla / ya la recordaba
    PUSH lr
    LD r1, r0, RL_OLVIDO
    JNZ r1, rla_o
    LD r1, r0, RL_DUP
    JZ r1, rla_n
    LD r1, r0, RL_CAMBIO
    JZ r1, rla_d
    CALL tk_escribir            ; la aprendida repetida paso a ser la mas reciente
rla_d:
    LI r1, str_rl1
    CALL puts
    LI r1, 0
    POP lr
    RET
rla_o:
    CALL tk_escribir
    LI r1, str_rl2
    CALL puts
    LI r1, str_tkp3
    CALL puts
    CALL tk_contar
    CALL putn
    LI r1, str_tkp4
    CALL puts
    LI r1, 0
    POP lr
    RET
rla_n:
    LI r1, 1
    POP lr
    RET

tk_escribir:                    ; escribe PERS en el disco (PERS_SECT sectores desde SAVE_SEC); usa r1, r2
    LI r1, 1                    ; tk51: ya se escribio
    ST r1, r0, TK_ESC
    LI r2, 0
tke_w:
    MOV r1, r2
    ADDI r1, SAVE_SEC
    ST r1, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ADDI r1, PERS
    ST r1, r0, DISK_ADDR
    LI r1, 2
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, PERS_SECT
    JNZ r1, tke_w
    JMP p2_escribir             ; tk63: y lo de P2, si cambio

; ---- B. orden de uso de las aprendidas (12..17)
rg_olv:                         ; (de rlib_guardar) llena y no repetida: se olvida la 12 y la nueva va a la 17
    LI r1, P_RLIB+156           ; 13..17 -> 12..16
    LI r2, P_RLIB+144
    LI r3, 60
    CALL copiar
    LI r1, RV_E
    LI r2, P_RLIB+204
    LI r3, 12
    CALL copiar
    LI r1, 1
    ST r1, r0, RL_OLVIDO
    JMP rg_x
rg_dup:                         ; (de rlib_guardar) ya estaba en RV_K: si es aprendida y no era la ultima, pasa al final
    LI r1, 1
    ST r1, r0, RL_DUP
    LD r1, r0, RV_K
    SLTI r1, 12
    JNZ r1, rg_x                ; de fabrica: no se mueve
    LD r5, r0, RV_K
rgd_l:                          ; r5 = la ultima ocupada
    MOV r1, r5
    ADDI r1, 1
    MOV r2, r1
    SLTI r2, RL_N
    JZ r2, rgd_u
    MULI r1, RL_ENT
    LD r1, r1, P_RLIB
    JZ r1, rgd_u
    ADDI r5, 1
    JMP rgd_l
rgd_u:
    LD r1, r0, RV_K
    SUB r5, r1                  ; cuantas hay despues
    JZ r5, rg_x                 ; ya era la mas reciente
    ST r5, r0, RM_T
    MOV r3, r5
    MULI r3, RL_ENT
    LD r2, r0, RV_K
    MULI r2, RL_ENT
    ADDI r2, P_RLIB             ; destino: la repetida
    MOV r1, r2
    ADDI r1, RL_ENT             ; origen: la siguiente
    CALL copiar
    LD r2, r0, RV_K             ; la repetida (= RV_E) al final
    LD r1, r0, RM_T
    ADD r2, r1
    MULI r2, RL_ENT
    ADDI r2, P_RLIB
    LI r1, RV_E
    LI r3, 12
    CALL copiar
    LI r1, 1
    ST r1, r0, RL_CAMBIO
    JMP rg_x

str_rl1:    .str "[ya la recordaba]\n"
str_rl2:    .str "[memoria llena: olvide la regla que hacia mas tiempo que no usabas]\n"

; =====================================================================
;  tk50: PRIMERO LA MEMORIA.  Antes de buscar se prueban las reglas aprendidas (12..17, de la mas
;  reciente a la mas vieja) que tienen las mismas entradas que el problema.  Si una cumple TODOS los
;  ejemplos (los de entrenamiento y los reservados, con el mismo evaluar y validar_prueba de la
;  busqueda), queda instalada y no se busca.  Solo con 6 ejemplos o mas (hay reservados), como para
;  guardar.  Cada slot pasa por verificar antes de instalarse (lo leido del disco no se ejecuta sin
;  verificar).  Si ninguna sirve, la cadena vuelve exactamente como estaba y se busca como en tk49.
; =====================================================================
.equ MF_K,    0xF2A0            ; entrada de P_RLIB que se prueba (17..12)
.equ MF_P,    0xF2A1            ; su direccion
.equ MF_W,    0xF2A2            ; (mf_slot) direccion de las 5 palabras
.equ MF_S,    0xF2A3            ; (mf_slot) slot donde van
.equ MF_BK,   0xF2B0            ; copia de la cadena (160 palabras desde P_EST) para dejarla como estaba

tk_memoria:                     ; -> r1 = 0 si una aprendida cumple todos los ejemplos (quedo instalada); r1 = 1 si no (cadena intacta)
    PUSH lr
    ST r0, r0, LG_HIT           ; tk53
    LD r1, r0, TK_K
    SLTI r1, 5
    JNZ r1, tkme_no             ; con menos de 5 ejemplos (tk65: antes 6) se busca como siempre
    LI r1, P_EST
    LI r2, MF_BK
    LI r3, 160
    CALL copiar
    LI r1, RL_N-1
    ST r1, r0, MF_K
tkme_l:
    LD r1, r0, MF_K
    MULI r1, RL_ENT
    ADDI r1, P_RLIB
    ST r1, r0, MF_P
    LD r2, r1, 1                ; entradas: las mismas que el problema
    LD r3, r0, TK_NIN
    SUB r2, r3
    JNZ r2, tkme_n
    LD r2, r1, 0                ; slots: 1 o 2 (0 = entrada vacia)
    ADDI r2, -1
    SLTI r2, 2
    JZ r2, tkme_n
    LI r2, 0
    LI r3, NSLOT
tkme_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    ST r2, r3, P_NC
    JNZ r3, tkme_c
    ADDI r1, 2                  ; slot A
    LI r2, 0
    CALL mf_slot
    JNZ r1, tkme_n
    LD r1, r0, MF_P
    LD r2, r1, 0
    ADDI r2, -1
    JZ r2, tkme_e
    ADDI r1, 7                  ; slot B
    LI r2, 1
    CALL mf_slot
    JNZ r1, tkme_n
tkme_e:
    CALL evaluar                ; los ejemplos de entrenamiento...
    JNZ r1, tkme_n
    CALL validar_prueba         ; ...y los reservados
    JNZ r1, tkme_n
tkme_si:
    LI r1, 10                   ; tk51: metodo (memoria)
    ST r1, r0, TK_MET
    LI r1, str_mf1
    CALL puts
    LI r1, 0
    POP lr
    RET
tkme_n:
    LD r1, r0, MF_K
    ADDI r1, -1
    ST r1, r0, MF_K
    SLTI r1, 12
    JZ r1, tkme_l
    CALL lg_memoria             ; tk53: las reglas largas
    JZ r1, tkme_si
    CALL cr_memoria             ; tk63: las del buscador de columnas
    JZ r1, tkme_si
    LI r1, MF_BK                ; ninguna: la cadena vuelve exactamente como estaba
    LI r2, P_EST
    LI r3, 160
    CALL copiar
tkme_no:
    LI r1, 1
    POP lr
    RET

mf_slot:                        ; r1 = 5 palabras (de P_RLIB), r2 = slot -> r1 = 0 si pasaron verificar y quedaron activas
    PUSH lr
    ST r1, r0, MF_W
    ST r2, r0, MF_S
    LI r2, 5
    CALL verificar
    JNZ r1, mfs_x
    LD r2, r0, MF_S
    SHLI r2, 4
    ADDI r2, P_MODS
    LD r1, r0, MF_W
    LI r3, 5
    CALL copiar
    LD r2, r0, MF_S
    LI r1, 1
    ST r1, r2, P_EST
    LI r1, 5
    ST r1, r2, P_NC
    LI r1, 0
mfs_x:
    POP lr
    RET

str_mf1:    .str "(ya la conocia: la aprendi en una sesion anterior y cumple todos tus ejemplos)\n"

; =====================================================================
;  tk51: EL SISTEMA APRENDE QUE METODO LE SIRVE.  Cada regla confirmada (con 6 ejemplos o mas) anota en un
;  historial de 8 (PERS+1016..1023, el mas nuevo al final) el metodo que la encontro: 1 voraz (1a pasada),
;  2 td_per, 3 td_dir, 4 td_poly, 5 td_q3, 6 tk_dos, 7 voraz (2a pasada), 8 cruz, 9 tope, 10 memoria.
;  Antes de buscar (despues de la memoria), si en el historial los metodos deducidos (2..5) ganaron al menos
;  2 veces y mas que la voraz (1 y 7), se prueban primero td_per, td_dir, td_poly y td_q3, en ese orden. Si uno
;  encuentra la regla se usa (con el mismo criterio de siempre: cada metodo exige todos sus ejemplos y los
;  reservados), salvo una de td_dir con modulo o xor, que puede ser casual: esa no se acepta antes que la voraz. Si ninguno, la cadena y todo lo que escriben esos metodos vuelve exactamente como estaba y se
;  busca como en tk50 (los deducidos vuelven a correr en su lugar: son deterministas).
; =====================================================================
.equ MT_M,     0xF350           ; metodo que se esta probando
.equ TK_MET,   0xF351           ; metodo que encontro la regla instalada (0 = ninguno)
.equ TK_ESC,   0xF352           ; 1 = tk_escribir ya escribio el disco al salir
.equ MT_ANOTO, 0xF353           ; 1 = el historial cambio al salir
.equ MT_V,     0xF354           ; (mt_guardar / mt_volver) 1 = volver
.equ MT_I,     0xF355           ; (mt_guardar / mt_volver) lugar en la tabla
.equ MT_D,     0xF356           ; (mt_guardar / mt_volver) posicion en la copia
.equ MT_RB,    0xF420           ; copia de las zonas de MT_REG: 160 + 64 + 1 + 8 + 15 + 46 + 165 + 192 = 651 palabras (0xF420..0xF6AA)
.equ MT_HIST,  PERS+1016        ; historial de metodos (8 palabras; tk_iniciar lo recupera con P_RLIB)

; zonas que escriben td_per, td_dir, td_poly y td_q3 (medido: union de las escrituras en 1099 sesiones, cuando
; encuentran la regla y cuando no): la cadena, las variables de evaluar y RV_T1, los canales, la propuesta, las
; variables de td_dir / td_cand, las de td_poly y las de td_dq / td_q3 / td_per. Si ninguno encuentra la regla, vuelven todas como estaban (incluye lo que muestra una regla
; deducida y la sugerencia de clase): solo quedan distintos la pila, el reloj y las variables propias (MT_*).
MT_REG:     .word P_EST, 160, VARS, 64, RV_T1, 1, CH, 8, PRO_N, 15, 0x8200, 46, 0xEA00, 165, 0xEC40, 192, 0

tk_metodos:                     ; -> r1 = 0 si un metodo deducido, probado primero por el historial, instalo la regla
    PUSH lr
    LD r1, r0, TK_NT
    JZ r1, tkmt_no              ; sin reservados (menos de 6 ejemplos): el orden de siempre
    LI r2, 0                    ; r2 = deducidos, r3 = voraz
    LI r3, 0
    LI r4, 8
tkmt_c:
    ADDI r4, -1
    LD r5, r4, MT_HIST
    MOV r6, r5
    ADDI r6, -2
    SLTI r6, 4                  ; 2..5
    ADD r2, r6
    MOV r6, r5
    ADDI r6, -11                ; tk54, tk55: dos rectas y proporcion tambien son deducidos
    SLTI r6, 6                  ; (tk56: y el condicional ; tk58: y la pieza ; tk62: y los metodos propios ; tk63: y el buscador de columnas)
    ADD r2, r6
    MOV r6, r5
    SEQI r6, 1
    ADD r3, r6
    MOV r6, r5
    SEQI r6, 7
    ADD r3, r6
    JNZ r4, tkmt_c
    MOV r6, r2
    SLTI r6, 2
    JNZ r6, tkmt_no             ; menos de 2 deducidos
    SLT r3, r2
    JZ r3, tkmt_no              ; la voraz gano tantas o mas veces
    LI r1, MT_REG
    LI r2, MT_RB
    CALL mt_guardar
    LI r1, 2
    ST r1, r0, MT_M
    CALL td_per
    JZ r1, tkmt_si
    LI r1, 3
    ST r1, r0, MT_M
    CALL td_linea               ; tk54
    JZ r1, tkmt_si
    LI r1, 12
    ST r1, r0, MT_M
    CALL td_frac                ; tk55
    JZ r1, tkmt_si
    LI r1, 3
    ST r1, r0, MT_M
    CALL td_dir
    JZ r1, tkmt_dir
    LI r1, 4
    ST r1, r0, MT_M
    CALL td_poly
    JZ r1, tkmt_si
    LI r1, 5
    ST r1, r0, MT_M
    CALL td_q3
    JZ r1, tkmt_si
    LI r1, 15
    ST r1, r0, MT_M
    LI r1, 0
    CALL mp_propios             ; tk62
    JZ r1, tkmt_si
    LI r1, 16
    ST r1, r0, MT_M
    CALL cr_rapida              ; tk63: con lo aprendido
    JZ r1, tkmt_si
    LI r1, 14
    ST r1, r0, MT_M
    CALL lp_buscar              ; tk58
    JZ r1, tkmt_si
    LI r1, 13
    ST r1, r0, MT_M
    LD r1, r0, TK_NIN           ; tk57: 2 con 1 entrada, 0 con mas
    SEQI r1, 1
    SHLI r1, 1
    CALL td_si                  ; tk56
    JZ r1, tkmt_si
    LI r1, 15
    ST r1, r0, MT_M
    LI r1, 5
    CALL mp_propios             ; tk62
    JZ r1, tkmt_si
tkmt_nv:
    LI r1, MT_REG
    LI r2, MT_RB
    CALL mt_volver              ; ninguno: todo como estaba
tkmt_no:
    LI r1, 1
    POP lr
    RET
tkmt_dir:                       ; td_dir con modulo o con xor puede ser casual (con ejemplos de un solo tipo encaja un
    LD r1, r0, DR_P             ; (19*a) mod 35 donde la voraz encuentra a + a/2): antes que la voraz no se acepta;
    LD r2, r0, DR_MD            ; todo vuelve como estaba y se busca en el orden de siempre (alli td_dir la vuelve a dar
    OR r1, r2                   ; si la voraz no encuentra otra)
    JNZ r1, tkmt_nv
tkmt_si:
    LD r1, r0, MT_M
    ST r1, r0, TK_MET
    LI r1, str_mt1
    CALL puts
    LI r1, 0
    POP lr
    RET

mt_volver:                      ; al reves
    LI r3, 1
    JMP mtg_0
mt_guardar:                     ; r1 = tabla de zonas (direccion, largo ... 0), r2 = adonde se copian (tk62: una rutina para todas las tablas)
    LI r3, 0
mtg_0:
    PUSH lr
    ST r1, r0, MT_I
    ST r2, r0, MT_D
    ST r3, r0, MT_V
mtg_l:
    LD r4, r0, MT_I
    LD r1, r4, 0
    JZ r1, sal_x
    LD r3, r4, 1
    ADDI r4, 2
    ST r4, r0, MT_I
    LD r2, r0, MT_D
    MOV r4, r2
    ADD r4, r3
    ST r4, r0, MT_D
    LD r4, r0, MT_V
    JZ r4, mtg_c
    MOV r4, r1
    MOV r1, r2
    MOV r2, r4
mtg_c:
    CALL copiar
    JMP mtg_l

tk_anotar:                      ; (al salir, regla confirmada con reservados) su metodo entra al final del historial
    LI r2, 0
tka_l:
    LD r1, r2, MT_HIST+1
    ST r1, r2, MT_HIST
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, 7
    JNZ r1, tka_l
    LD r1, r0, TK_MET
    ST r1, r0, MT_HIST+7
    LI r1, 1
    ST r1, r0, MT_ANOTO
    RET

str_mt1:    .str "(la encontre rapido: probe primero los metodos que mas te sirvieron ultimamente)\n"

; =====================================================================
;  tk54, tk57: RECTAS (1 entrada)
;  td_linea:  y = m*a + c con m negativo (o con m, c que td_dir no prueba), exacta en todos los ejemplos.  Va antes de
;     td_dir, que a una recta que baja le encajaba un modulo casual: 1000-3a salia como (989*a + 8) mod 992.
;  (td_rectas, dos rectas con un corte, se saco en tk57: la cubre td_si)
; =====================================================================
.equ RE_C,    0xFB43
.equ RE_LO,   0xFB45            ; el corte esta en (LO, HI]
.equ RE_HI,   0xFB46
.equ RE_PK,   0xFB49
.equ RE_PH,   0xFB4A            ; sugerencia X+1 (0 = ninguna)
.equ RE_J,    0xFB4B
.equ RE_NH,   0xFB4C            ; sugerencias de este metodo en la sesion
.equ RE_ON,   0xFB4D            ; 12 td_frac o 13 td_si si en esta sesion ya sirvio: tras una correccion se prueba primero

re_abs:                         ; r1 -> r1 = |r1|, r2 = signo
    MOV r2, r1
    SHRI r2, 31
    JZ r2, rea_x
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
    LI r2, 1
rea_x:
    RET

re_emite:                       ; r1 = m, r2 = c: agrega al modulo  r1 = m*r1 + c  (hasta 4 palabras)
    PUSH lr
    ST r2, r0, RE_C
    JNZ r1, ree_m
    MOV r4, r2                  ; m = 0: la constante
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL emit_i
    JMP ree_x
ree_m:
    CALL re_abs
    ST r2, r0, RE_J
    MOV r4, r1
    SEQI r1, 1
    JNZ r1, ree_c
    LI r1, OP_MULI
    LI r2, 1
    LI r3, 0
    CALL emit_i
ree_c:
    LD r1, r0, RE_J
    JZ r1, ree_p
    LD r4, r0, RE_C             ; m < 0:  c - |m|*r1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LI r1, OP_SUB
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP ree_x
ree_p:
    LD r4, r0, RE_C
    JZ r4, ree_x
    LI r1, 32768
    ADD r1, r4
    SHRI r1, 16
    JNZ r1, ree_g
    LI r1, OP_ADDI              ; entra con signo en 16 bits
    LI r2, 1
    LI r3, 0
    CALL emit_i
    JMP ree_x
ree_g:
    MOV r1, r4
    CALL re_abs
    ST r2, r0, RE_J
    MOV r4, r1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LI r1, OP_ADD
    LD r2, r0, RE_J
    ADD r1, r2                  ; OP_SUB = OP_ADD + 1
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
ree_x:
    POP lr
    RET

td_linea:                       ; tk57: con el motor de td_frac -> r1 = 0 si instalo la recta
    PUSH lr
    CALL fr_ini
    JNZ r1, rln_no
    LD r1, r0, TD_N
    SEQI r1, 1
    JZ r1, rln_no
    LI r1, fr_tab
    ST r1, r0, FR_R
    CALL fr_fila                ; 2: exacta, w = FR_M*a + FR_X ; w = y  o  -y si baja (FR_SG)
    SEQI r1, 2
    JZ r1, rln_no
    LD r1, r0, FR_M
    LD r2, r0, FR_X
    LD r3, r0, FR_SG
    JZ r3, rln_p
    LI r3, 0                    ; baja
    SUB r3, r1
    MOV r1, r3
    LI r3, 0
    SUB r3, r2
    MOV r2, r3
    MOV r3, r2                  ; c en 0..65535
    SHRI r3, 16
    JNZ r3, rln_no
    JMP rln_si
rln_p:
    MOV r3, r1                  ; sube: 1..1023 con c de 16 bits con signo es de td_dir (y se ve como siempre)
    SLTI r3, 1024
    JZ r3, rln_si
    LI r3, 32768
    ADD r3, r2
    SHRI r3, 16
    JZ r3, rln_no
rln_si:
    ST r1, r0, Q3_M0            ; se muestra como td_q3 con un solo termino (a)
    ST r2, r0, Q3_C
    ST r0, r0, Q3_M1
    ST r0, r0, Q3_M2
    ST r0, r0, Q3_T0
    CALL re_abs
    SHRI r1, 16
    JNZ r1, rln_no
    LD r1, r0, Q3_C
    CALL re_abs
    SHRI r1, 16
    JNZ r1, rln_no
    LI r1, 4
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    ST r0, r0, PRO_N
    LI r1, 0                    ; r1 = a
    LI r2, 1
    CALL fr_carga
    LD r1, r0, Q3_M0
    LD r2, r0, Q3_C
    CALL re_emite
    JMP di_f                    ; verificar, instalar, evaluar y validar_prueba (como todos los deducidos)
rln_no:
    LI r1, 1
    POP lr
    RET
RE_RED:     .word 1000, 500, 100, 50, 10, 5, 0

re_corte:                       ; hueco (RE_LO, RE_HI] -> RE_PK = el corte mas redondo ; RE_PH = ejemplo a pedir + 1 (si hace falta)
    LI r5, 0
rct_u:
    LD r2, r5, RE_RED
    JZ r2, rct_u0
    LD r1, r0, RE_HI
    DIV r1, r2
    MUL r1, r2
    LD r3, r0, RE_LO
    MOV r4, r3
    SLT r3, r1
    JNZ r3, rct_u1
    SUB r4, r1                  ; tk56: si ya hubo sugerencias y lo redondo es el ultimo de la izquierda: "a > 100", K = 101
    JNZ r4, rct_u2
    JZ r1, rct_u2
    LD r4, r0, RE_NH
    JZ r4, rct_u2
    ADDI r1, 1
    JMP rct_u1
rct_u2:
    ADDI r5, 1
    JMP rct_u
rct_u0:
    LD r1, r0, RE_HI
rct_u1:
    ST r1, r0, RE_PK
    LD r2, r0, RE_HI            ; que ejemplo del hueco pedir
    LD r3, r0, RE_LO
    MOV r4, r2
    SUB r4, r3
    SLTI r4, 2
    JNZ r4, rct_x               ; vecinos: el corte es seguro
    MOV r4, r1
    SUB r4, r2
    JZ r4, rct_m
    ADDI r1, -1                 ; redondo adentro: K-1 y despues K
    MOV r4, r3
    SLT r4, r1
    JNZ r4, rct_h
    ADDI r1, 1
    JMP rct_h
rct_m:
    MOV r1, r2                  ; si no, el del medio
    ADD r1, r3
    SHRI r1, 1
rct_h:
    ADDI r1, 1
    ST r1, r0, RE_PH
rct_x:
    RET

str_re2:    .str ": y = "
str_re3:    .str "; si no: y = "

; =====================================================================
;  tk55: PORCENTAJES Y PROPORCIONES
;  td_frac:  y = S + K +/- (m*T + c) / d   (division entera), 0 <= c < d, m > 0.  T y S son cuentas simples de las entradas
;     (a, a*b, a+b, ...; S puede faltar): a*15/100, 9a/5 + 32, 500 - a/3, a + a*b/100, (a+b+c)/3.
;  Para cada pareja (T, S) y cada d (2..100, 200, 1000): la pendiente entre los dos extremos deja pocos m posibles; para cada m,
;     cada ejemplo da un intervalo para C:  d*w - m*u <= C <= d*w - m*u + d-1.  Si la interseccion no es vacia, hay regla.
;  Entre todas gana la mas sencilla (costo: denominador comun, y C = 0, K entero, redondeo o cualquiera).
;  Con 1 entrada, si otra casi igual de sencilla tambien cumple todo, se pide un ejemplo donde las dos dan distinto.
; =====================================================================
.equ FR_U,    0xFB60            ; T de cada ejemplo (hasta 21)
.equ FR_W,    0xFB80            ; y - S (o S - y)
.equ FR_NE,   0xFBA0            ; ejemplos (con los reservados)
.equ FR_R,    0xFBA1            ; fila de fr_tab
.equ FR_K,    0xFBA2
.equ FR_LO,   0xFBA3            ; ejemplo con T minimo / maximo
.equ FR_HI,   0xFBA4
.equ FR_D,    0xFBA5            ; ancho de T entre extremos ; subida de w
.equ FR_DW,   0xFBA6
.equ FR_SG,   0xFBA7
.equ FR_DD,   0xFBA8            ; d y m en curso
.equ FR_M,    0xFBA9
.equ FR_MX,   0xFBAA
.equ FR_L,    0xFBAB            ; intervalo de C
.equ FR_H,    0xFBAC
.equ FR_G,    0xFBAD            ; costo del denominador
.equ FR_BC,   0xFBAE            ; costo de la mejor
.equ FR_P,    0xFBAF            ; pasada: 0 busca la mejor ; 1 busca con que ejemplo asegurarla
.equ FR_SUG,  0xFBB0            ; X+1
.equ FR_IN,   0xFBB1            ; entrada de fr_pred
.equ FR_X,    0xFBB2
.equ FR_Y,    0xFBB3
.equ FR_B,    0xFBB8            ; la mejor:   T, S, signo, m, d, c, K
.equ FR_Q,    0xFBC0            ; otra
.equ FR_PA,   0xFBC8            ; (fr_pre2)
.equ FR_PS,   0xFBC9
.equ FR_V,    0xFC00            ; la instalada (para mostrarla y guardarla): 7 palabras ; en td_si 16: parte 1, parte 2, condicion, K
.equ FR_A,    0xFBD8            ; (fr_term, fr_emite)

; cuentas: i0 | op1<<2 | i1<<4 | op2<<6 | i2<<8   (op: 0 nada, 1 suma, 2 producto ; i: 0..2 = a, b, c ; 3 = no hay)
fr_tab:     .word 0, 3,  8, 3,  0xFFFF
fr_tab2:    .word 0, 3,  1, 3                   ; (tk56: solo en una parte de un condicional)
            .word 24, 3,  20, 3,  24, 0,  24, 1,  1, 0,  0, 1,  0xFFFF
fr_tab3:    .word 0, 3,  1, 3,  2, 3
            .word 664, 3,  596, 3,  24, 2,  41, 0,  664, 24,  660, 3,  0xFFFF

fr_val:                         ; r1 = cuenta, r2 = direccion de las entradas -> r1 = valor (usa r3, r4, r5)
    MOV r3, r1
    MOV r4, r1
    ANDI r4, 3
    LI r1, 0
    SEQI r4, 3
    JNZ r4, frv_x
    MOV r4, r3
    ANDI r4, 3
    ADD r4, r2
    LD r1, r4, 0
frv_l:
    SHRI r3, 2
    MOV r4, r3
    ANDI r4, 3
    JZ r4, frv_x
    MOV r5, r3
    SHRI r5, 2
    ANDI r5, 3
    ADD r5, r2
    LD r5, r5, 0
    SHRI r3, 2
    SEQI r4, 1
    JNZ r4, frv_s
    MUL r1, r5
    JMP frv_l
frv_s:
    ADD r1, r5
    JMP frv_l
frv_x:
    RET

fr_vs:                          ; como fr_val, para S: con su multiplicador
    PUSH lr
    PUSH r1
    CALL fr_val
    POP r3
    SHRI r3, 16
    JZ r3, fvs_x
    LI r4, 32768
    XOR r3, r4
    SUB r3, r4
    MUL r1, r3
fvs_x:
    POP lr
    RET

fr_fila:                        ; arma FR_U, FR_W de la fila FR_R -> r1 = 0 sirve ; 1 no ; 2 es exacta (una recta en T): la buscan otros
    PUSH lr
    ST r0, r0, FR_K
    ST r0, r0, FR_LO
    ST r0, r0, FR_HI
    ST r0, r0, FR_SG
frf_l:
    LD r1, r0, FR_K
    CALL fr_ex
    ST r1, r0, FR_X
    MOV r2, r1
    LD r6, r0, FR_R
    LD r1, r6, 0
    CALL fr_val
    LD r7, r0, FR_K
    ST r1, r7, FR_U
    MOV r3, r1
    SHRI r3, 20
    JNZ r3, frf_no              ; T demasiado grande para no desbordar
    LD r3, r0, FR_LO
    LD r3, r3, FR_U
    MOV r4, r1
    SLT r4, r3
    JZ r4, frf_a
    ST r7, r0, FR_LO
frf_a:
    LD r3, r0, FR_HI
    LD r3, r3, FR_U
    SLT r3, r1
    JZ r3, frf_b
    ST r7, r0, FR_HI
frf_b:
    LD r1, r6, 1
    LD r2, r0, FR_KM            ; tk57
    OR r1, r2
    LD r2, r0, FR_X
    CALL fr_vs
    LD r2, r0, FR_X
    LD r3, r0, TD_N
    ADD r2, r3
    LD r2, r2, 0
    SUB r2, r1
    ST r2, r7, FR_W
    ADDI r7, 1
    ST r7, r0, FR_K
    LD r1, r0, FR_NE
    SLT r7, r1
    JNZ r7, frf_l
    LD r3, r0, FR_LO
    LD r4, r0, FR_HI
    LD r1, r4, FR_U
    LD r2, r3, FR_U
    SUB r1, r2
    ST r1, r0, FR_D
    JZ r1, frf_no
    LD r1, r4, FR_W
    LD r2, r3, FR_W
    SUB r1, r2
    ST r1, r0, FR_DW
    SHRI r1, 31
    JZ r1, frf_d
    ST r1, r0, FR_SG            ; baja: se trabaja con S - y
    LD r2, r0, FR_DW
    LI r1, 0
    SUB r1, r2
    ST r1, r0, FR_DW
    LD r3, r0, FR_NE
frf_n:
    ADDI r3, -1
    LD r2, r3, FR_W
    LI r1, 0
    SUB r1, r2
    ST r1, r3, FR_W
    JNZ r3, frf_n
frf_d:                          ; al menos 4 valores distintos de w
    LD r1, r0, SI_ON            ; tk56: en una parte de un condicional, primero si es exacta
    JNZ r1, frf_x
frf_d0:
    LI r6, 0
    LI r3, 0
frf_e:
    MOV r4, r3
    LD r1, r3, FR_W
frf_f:
    JZ r4, frf_g
    ADDI r4, -1
    LD r2, r4, FR_W
    SUB r2, r1
    JZ r2, frf_h
    JMP frf_f
frf_g:
    ADDI r6, 1
frf_h:
    ADDI r3, 1
    MOV r1, r3
    LD r2, r0, FR_NE
    SLT r1, r2
    JNZ r1, frf_e
    SLTI r6, 4
    JNZ r6, frf_no
    LD r1, r0, SI_ON
    JNZ r1, frf_si
frf_x:
    LD r1, r0, FR_DW            ; w = m*T + C exacta?
    LD r2, r0, FR_D
    MOV r5, r1
    DIV r1, r2
    MOV r4, r1
    MUL r4, r2
    SUB r4, r5
    JNZ r4, frf_ne
    LD r3, r0, FR_U
    MUL r3, r1
    LD r5, r0, FR_W
    SUB r5, r3                  ; C
    LD r6, r0, FR_NE
frf_i:
    ADDI r6, -1
    LD r3, r6, FR_U
    MUL r3, r1
    ADD r3, r5
    LD r4, r6, FR_W
    SUB r3, r4
    JNZ r3, frf_ne
    JNZ r6, frf_i
    ST r1, r0, FR_M             ; tk56
    ST r5, r0, FR_X
    LI r1, 2
    POP lr
    RET
frf_ne:
    LD r1, r0, SI_ON
    JNZ r1, frf_d0
frf_si:
    LI r1, 0
    POP lr
    RET
frf_no:
    LI r1, 1
    POP lr
    RET

fr_ex:                          ; r1 = k -> r1 = direccion ; en td_si, el k-esimo de la parte (orden SI_P desde SI_A)
    LD r2, r0, SI_ON
    JZ r2, td_ex
    LD r2, r0, SI_A
    ADD r1, r2
    LD r1, r1, SI_P
    JMP td_ex

fr_den:                         ; prueba el denominador FR_DD con todos sus m
    PUSH lr
    LD r5, r0, FR_DD            ; costo: 0 (2..10, 12), 8 (20, 25, 50, 100), 32 (los demas)  + d/8
    MOV r1, r5
    SLTI r1, 11
    MOV r2, r5
    SEQI r2, 12
    OR r1, r2
    LI r2, 0
    JNZ r1, frd_c
    LI r2, 8
    MOV r1, r5
    SEQI r1, 20
    JNZ r1, frd_c
    MOV r1, r5
    SEQI r1, 25
    JNZ r1, frd_c
    MOV r1, r5
    SEQI r1, 50
    JNZ r1, frd_c
    MOV r1, r5
    SEQI r1, 100
    JNZ r1, frd_c
    LD r2, r0, SI_ON            ; tk56: en un condicional, solo d comunes
    JNZ r2, frd_fin
    LI r2, 32
frd_c:
    LD r1, r0, SI_ON            ; y T tiene que recorrer al menos d (con a de 0 a 9 encajaba 93a/50)
    JZ r1, frd_c2
    LD r1, r0, FR_D
    SLT r1, r5
    JNZ r1, frd_fin
frd_c2:
    MOV r1, r5
    SHRI r1, 3
    ADD r2, r1
    LD r1, r0, SI_ON            ; tk56: en un condicional se prefieren las partes exactas
    MULI r1, 10
    ADD r2, r1
    ST r2, r0, FR_G
    LD r1, r0, FR_DW            ; m entre (d*dw - (d-1)) / D (hacia arriba) y (d*dw + d-1) / D
    MUL r1, r5
    MOV r2, r1
    ADD r1, r5
    ADDI r1, -1
    LD r3, r0, FR_D
    DIV r1, r3
    MOV r4, r1
    SLTI r4, 1024
    JNZ r4, frd_x
    LI r1, 1023
frd_x:
    ST r1, r0, FR_MX
    LI r1, 1
    MOV r4, r5                  ; d*dw <= d-1: desde 1
    ADDI r4, -1
    MOV r6, r4
    SLT r6, r2
    JZ r6, frd_m0
    SUB r2, r4
    ADD r2, r3
    ADDI r2, -1
    DIV r2, r3
    MOV r1, r2
frd_m0:
    ST r1, r0, FR_M
frd_m:
    LD r1, r0, FR_M
    LD r2, r0, FR_MX
    SLT r2, r1
    JNZ r2, frd_fin
    LD r5, r0, FR_DD
    MOV r2, r1
    MOD r2, r5
    JZ r2, frd_nx               ; m/d entero: no es una fraccion
    LI r6, 0                    ; L, H corridos 2^31 para comparar con signo
    LI r7, 0
    ADDI r7, -1
    LI r8, 32768
    SHLI r8, 16
    LD r9, r0, FR_NE
frd_k:
    ADDI r9, -1
    LD r2, r9, FR_W
    MUL r2, r5
    LD r3, r9, FR_U
    MUL r3, r1
    SUB r2, r3
    ADD r2, r8
    MOV r3, r6
    SLT r3, r2
    JZ r3, frd_k1
    MOV r6, r2
frd_k1:
    ADD r2, r5
    ADDI r2, -1
    MOV r3, r2
    SLT r3, r7
    JZ r3, frd_k2
    MOV r7, r2
frd_k2:
    MOV r3, r7
    SLT r3, r6
    JNZ r3, frd_nx              ; interseccion vacia
    JNZ r9, frd_k
    SUB r6, r8
    SUB r7, r8
    ST r6, r0, FR_L
    ST r7, r0, FR_H
    CALL fr_ces
frd_nx:
    LD r1, r0, FR_M
    ADDI r1, 1
    ST r1, r0, FR_M
    JMP frd_m
frd_fin:
    POP lr
    RET

fr_fdiv:                        ; r1 = C (con signo) -> r1 = C div d hacia abajo, r2 = resto 0..d-1   (d = FR_DD)
    LD r2, r0, FR_DD
    LI r3, 32768
    SHLI r3, 16
    DIV r3, r2                  ; B: C + d*B no es negativo
    MOV r4, r3
    MUL r4, r2
    ADD r4, r1
    MOV r1, r4
    DIV r1, r2
    MOD r4, r2
    SUB r1, r3
    MOV r2, r4
    RET

fr_ces:                         ; los C sencillos del intervalo [FR_L, FR_H]
    PUSH lr
    ST r0, r0, FR_Y             ; 1 = ya hubo alguno sencillo
    LD r1, r0, FR_H
    CALL fr_fdiv
    LD r3, r0, FR_H
    LD r4, r0, FR_L
    SUB r3, r4
    SLT r3, r2
    JNZ r3, frc_r               ; no hay multiplo de d
    LI r3, 1
    ST r3, r0, FR_Y
    LI r2, 0
    JZ r1, frc_1                ; C = 0
    MOV r3, r1
    SEQI r3, 1
    JZ r3, frc_2
    LD r3, r0, FR_DD            ; C = d y tambien C = d-1: antes el redondeo para arriba
    LD r4, r0, FR_L
    SUB r3, r4
    LI r2, 8
    JZ r3, frc_1
    LI r2, 20
    JMP frc_1
frc_2:
    LI r2, 8
frc_1:
    LD r3, r0, FR_DD
    MUL r1, r3
    CALL fr_cand
frc_r:                          ; C = d/2 (redondeo al mas cercano) y C = d-1 (para arriba)
    LD r1, r0, FR_DD
    SHRI r1, 1
    CALL frc_t
    LD r1, r0, FR_DD
    ADDI r1, -1
    CALL frc_t
    LD r1, r0, FR_Y
    JNZ r1, frc_x
    LD r1, r0, FR_G             ; cualquier C: solo con d = 2..10 y 12 (con mas, encajaba (41*a + 6)/50 donde era a/2 + a/3)
    SLTI r1, 8
    JZ r1, frc_x
    LD r1, r0, FR_L             ; el mas cercano a 0, y el otro extremo un poco mas caro
    LD r3, r0, FR_H
    MOV r2, r1
    SHRI r2, 31
    JZ r2, frc_p
    MOV r2, r1
    MOV r1, r3
    MOV r3, r2
frc_p:
    ST r3, r0, FR_X
    LI r2, 32
    CALL fr_cand
    LD r1, r0, FR_X
    LI r2, 36
    CALL fr_cand
frc_x:
    POP lr
    RET
frc_t:                          ; r1 = C >= 0: si esta en el intervalo, candidato
    LD r2, r0, FR_H
    MOV r3, r2
    SHRI r3, 31
    JNZ r3, frc_tx
    SLT r2, r1
    JNZ r2, frc_tx
    LD r2, r0, FR_L
    MOV r3, r2
    SHRI r3, 31
    JNZ r3, frc_ts
    MOV r3, r1
    SLT r3, r2
    JNZ r3, frc_tx
frc_ts:
    LI r2, 1
    ST r2, r0, FR_Y
    LI r2, 16
    JMP fr_cand
frc_tx:
    RET

fr_cand:                        ; r1 = C, r2 = costo de C
    PUSH lr
    JZ r1, frn_0
    LD r3, r0, FR_DD
    SEQI r3, 1
    JNZ r3, frn_0
    LD r3, r0, SI_ON            ; tk56: en un condicional, algo sumado solo si d divide a 100 (6a/7 - 1 era casual)
    JZ r3, frn_c
    LI r3, 100
    LD r4, r0, FR_DD
    MOD r3, r4
    JNZ r3, frn_x
                                ; (y antes del final, con K no: 11a/5 - 2 le ganaba a un tope)
    LD r4, r0, SI_CT
    JNZ r4, frn_c
    MOV r4, r2
    SEQI r4, 8
    JNZ r4, frn_x
frn_c:
    LD r3, r0, FR_NE            ; con menos de 8 ejemplos, solo m*T/d sin nada sumado
    SLTI r3, 8
    JZ r3, frn_0
    LD r3, r0, LP_ON            ; tk60: con una pieza, no (2a salia a - 15 + x/2)
    JNZ r3, frn_x
    LD r3, r0, SI_CT            ; tk56: en un condicional, al final y con 5 o mas, tambien + K entero si d es 2..10
    JZ r3, frn_x
    LD r3, r0, FR_NE
    SLTI r3, 5
    JNZ r3, frn_x
    LD r3, r0, FR_G
    SLTI r3, 12
    JZ r3, frn_x
    MOV r3, r2
    SEQI r3, 8                  ; (el costo de C = K*d)
    JZ r3, frn_x
frn_0:
    LD r3, r0, FR_G
    ADD r2, r3
    LD r3, r0, FR_BC
    LD r4, r0, FR_P
    JNZ r4, frn_2
    MOV r4, r2
    SLT r4, r3
    JZ r4, frn_x
    ST r2, r0, FR_BC
    LI r7, FR_B
    CALL fr_arma
    JMP frn_x
frn_2:                          ; 2a pasada: otra casi igual de sencilla: ?donde da distinto?
    LD r4, r0, FR_SUG
    JNZ r4, frn_x
    ADDI r3, 21
    SLT r2, r3
    JZ r2, frn_x
    LI r7, FR_Q
    CALL fr_arma
    LI r9, 0
frn_l:
    LD r1, r9, fr_xs            ; 100, 1000, 10000 y despues 1..255
    MOV r2, r9
    SLTI r2, 3
    JNZ r2, frn_p
    MOV r1, r9
    ADDI r1, -2
frn_p:
    ST r1, r0, FR_IN
    LI r7, FR_B
    CALL fr_pred
    ST r1, r0, FR_K
    LI r7, FR_Q
    CALL fr_pred
    LD r2, r0, FR_K
    MOV r3, r1
    SUB r3, r2
    JZ r3, frn_n
    LI r3, 60000                ; las dos tienen que ser respuestas que se puedan escribir
    SLT r1, r3
    SLT r2, r3
    AND r1, r2
    JZ r1, frn_n
    LD r1, r0, FR_IN
    ADDI r1, 1
    ST r1, r0, FR_SUG
    JMP frn_x
frn_n:
    ADDI r9, 1
    MOV r1, r9
    SLTI r1, 258
    JNZ r1, frn_l
frn_x:
    POP lr
    RET
fr_xs:      .word 100, 1000, 10000

fr_arma:                        ; r1 = C, r7 = destino: T, S, signo, m, d, c, K
    PUSH lr
    CALL fr_fdiv
    ST r2, r7, 5
    LD r3, r0, FR_SG
    ST r3, r7, 2
    JZ r3, fra_p
    LI r3, 0
    SUB r3, r1
    MOV r1, r3
fra_p:
    ST r1, r7, 6
    LD r3, r0, FR_R
    LD r1, r3, 0
    ST r1, r7, 0
    LD r1, r3, 1
    LD r3, r0, FR_KM
    OR r1, r3
    ST r1, r7, 1
    LD r1, r0, FR_M
    ST r1, r7, 3
    LD r1, r0, FR_DD
    ST r1, r7, 4
    POP lr
    RET

fr_pred:                        ; r7 = regla (1 entrada, en FR_IN) -> r1 = lo que responde
    LI r2, FR_IN
fr_pre2:                        ; r7 = regla, r2 = direccion de las entradas -> r1
    PUSH lr
    ST r2, r0, FR_PA
    LD r1, r7, 1
    CALL fr_vs
    LD r2, r7, 6
    ADD r1, r2
    ST r1, r0, FR_PS
    LD r1, r7, 0
    LD r2, r0, FR_PA
    CALL fr_val
    LD r2, r7, 3
    MUL r1, r2
    LD r2, r7, 5
    ADD r1, r2
    LD r2, r7, 4
    DIV r1, r2
    LD r2, r7, 2
    JZ r2, frp_s
    MOV r2, r1
    LI r1, 0
    SUB r1, r2
frp_s:
    LD r2, r0, FR_PS
    ADD r1, r2
    POP lr
    RET

fr_todas:                       ; recorre filas y denominadores -> r1 = 0 ; 2 = hay una exacta
    PUSH lr
    LI r1, fr_tab
    LD r2, r0, TD_N
    ADDI r2, -1
    JZ r2, frt_f0
    LI r1, fr_tab2
    LI r3, 4
    ADDI r2, -1
    JZ r2, frt_f1
    LI r1, fr_tab3
    LI r3, 6
    LD r2, r0, MP_ON            ; tk62
    LD r4, r0, SI_ON
    AND r2, r4
    JZ r2, frt_f1
    CALL mp_filas
    JMP frt_f0
frt_f1:
    LD r2, r0, SI_ON
    JNZ r2, frt_f0
    ADD r1, r3
frt_f0:
    LD r2, r0, LP_ON            ; tk58
    JZ r2, frt_f2
    LI r1, lp_tab
frt_f2:
    ST r1, r0, FR_R
frt_f:
    LD r1, r0, FR_R
    LD r2, r0, LP_FIN
    SUB r2, r1
    JZ r2, frt_ok
    LD r1, r1, 0
    LI r2, 65535
    SUB r1, r2
    JZ r1, frt_ok
    CALL fr_fila
    MOV r2, r1
    SEQI r2, 2
    JZ r2, frt_e
    LD r2, r0, SI_ON
    JZ r2, frt_x
    CALL si_exa
    JMP frt_n
frt_e:
    JNZ r1, frt_n
    LD r1, r0, SI_ON            ; tk56: con una parte exacta no hacen falta fracciones
    JZ r1, frt_e2
    LD r1, r0, FR_BC
    SLTI r1, 10
    JNZ r1, frt_n
frt_e2:
    LI r1, 2
frt_d:
    ST r1, r0, FR_DD
    CALL fr_den
    LD r1, r0, FR_DD
    ADDI r1, 1
    MOV r2, r1
    SLTI r2, 101
    JNZ r2, frt_d
    MOV r2, r1                  ; despues de 100: 200 y 1000
    SEQI r2, 101
    LI r1, 200
    JNZ r2, frt_d
    LD r2, r0, FR_DD
    SEQI r2, 200
    LI r1, 1000
    JNZ r2, frt_d
frt_n:
    LD r1, r0, FR_R
    ADDI r1, 2
    ST r1, r0, FR_R
    JMP frt_f
frt_ok:
    LI r1, 0
frt_x:
    POP lr
    RET

fr_carga:                       ; r1 = cuenta (sin 3), r2 = registro: agrega las instrucciones que la dejan en el registro (temporal r2)
    PUSH lr
    ST r1, r0, FR_A
    ST r2, r0, FR_A+1
    MOV r4, r1
    ANDI r4, 3
    CALL fr_ch
    LI r1, OP_LD
    LI r3, 0
    CALL emit_i
fre_l:
    LD r1, r0, FR_A
    SHRI r1, 2
    ST r1, r0, FR_A
    MOV r2, r1
    ANDI r2, 3
    JZ r2, fre_x
    SHRI r1, 2
    ANDI r1, 3
    MOV r4, r1
    CALL fr_ch
    LI r1, OP_LD
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LD r3, r0, FR_A
    MOV r2, r3
    SHRI r2, 2
    ST r2, r0, FR_A
    ANDI r3, 3
    LI r1, OP_ADD
    SEQI r3, 1
    JNZ r3, fre_o
    LI r1, OP_MUL
fre_o:
    LD r2, r0, FR_A+1
    LI r3, 2
    LI r4, 0
    CALL emit_i
    JMP fre_l
fre_x:
    POP lr
    RET

fr_ch:                          ; r4 = entrada de una cuenta -> r4 = su canal (tk58: con una pieza, 0 es lo que ella dejo en c7)
    LD r1, r0, LP_ON
    JZ r1, frh_c
    JZ r4, frh_x
    PUSH lr
    CALL lp_map
    POP lr
frh_c:
    ADDI r4, CH
    RET
frh_x:
    LI r4, CH+7
    RET
lp_map:                         ; r4 = 1..3 -> entrada 0..2: con 3 entradas, 1 = c, 2 = a, 3 = b ; si no, 1 = a, 2 = b
    LD r1, r0, TK_NIN
    ADDI r4, -1
    SLTI r1, 3
    JNZ r1, lp_pi
    ADDI r4, 2
    MODI r4, 3
    JMP lp_pi                   ; tk60: y en el orden de la pieza

fr_inst:                        ; instala FR_B -> r1 = 0 si vale
    PUSH lr
    LI r1, 7
    ST r1, r0, DR_NEXT
    CALL td_limpiar
    CALL fr_code
    JZ r1, di_f
    POP lr
    RET
fr_h:                           ; multiplicador de S en FR_B -> r1 = |h| (0 = no tiene), r2 = 1 si es negativo
    LD r1, r0, FR_B+1
    SHRI r1, 16
    LI r2, 32768
    XOR r1, r2
    SUB r1, r2
    JMP re_abs
fr_code:                        ; tk56: el modulo de FR_B hasta dejar el resultado en r1 -> r1 = 0 ; 1 si no entra
    PUSH lr
    ST r0, r0, PRO_N
    CALL fr_h
    LD r2, r0, FR_B+3
    OR r1, r2
    JNZ r1, fri_t               ; (m = 0 con multiplicador: 0*T + h*S)
    LD r1, r0, FR_B+1           ; m = 0:  K  o  S + K
    SEQI r1, 3
    JZ r1, fri_z
    LD r2, r0, FR_B+6
    MOV r3, r2
    SHRI r3, 16
    JNZ r3, fri_no
    LI r1, 0
    CALL re_emite
    JMP fri_si
fri_z:
    LD r1, r0, FR_B+1
    LI r2, 1
    CALL fr_carga
    JMP fri_k
fri_t:
    LD r1, r0, FR_B
    LI r2, 1
    CALL fr_carga               ; r1 = T
    LD r4, r0, FR_B+3
    MOV r1, r4
    SEQI r1, 1
    JNZ r1, fri_c
    LI r1, OP_MULI
    LI r2, 1
    LI r3, 0
    CALL emit_i
fri_c:
    LD r4, r0, FR_B+5
    JZ r4, fri_d
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
fri_d:
    LD r4, r0, FR_B+4
    MOV r1, r4
    SEQI r1, 1
    JNZ r1, fri_d1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LI r1, OP_DIV
    LI r2, 1
    LI r3, 2
    LI r4, 0
    CALL emit_i
fri_d1:
    LD r1, r0, FR_B+2
    JNZ r1, fri_r
    LD r1, r0, FR_B+1           ; + : r1 = r1 + S + K
    SEQI r1, 3
    JNZ r1, fri_k
    LD r1, r0, FR_B+1
    LI r2, 3
    CALL fr_carga
    CALL fr_h                   ; tk57: S por su multiplicador
    ST r2, r0, FR_A
    MOV r4, r1
    SLTI r1, 2
    JNZ r1, fri_h
    LI r1, OP_MULI
    LI r2, 3
    LI r3, 0
    CALL emit_i
fri_h:
    LI r1, OP_ADD
    LD r2, r0, FR_A             ; (OP_SUB = OP_ADD + 1)
    ADD r1, r2
    LI r2, 1
    LI r3, 3
    LI r4, 0
    CALL emit_i
fri_k:
    LD r1, r0, FR_B+6           ; |K| entra en 16 bits?
    CALL re_abs
    SHRI r1, 16
    JNZ r1, fri_no
    LI r1, 1
    LD r2, r0, FR_B+6
    CALL re_emite
    JMP fri_si
fri_r:                          ; - : r3 = S + K ; r1 = r3 - r1
    LD r4, r0, FR_B+6
    LD r1, r0, FR_B+1
    SEQI r1, 3
    JZ r1, fri_s
    MOV r1, r4                  ; sin S: K en 0..65535
    SHRI r1, 16
    JNZ r1, fri_no
    LI r1, OP_LI
    JMP fri_e
fri_s:
    LD r1, r0, FR_B+1
    LI r2, 3
    CALL fr_carga
    LD r4, r0, FR_B+6
    JZ r4, fri_u
    LI r1, 32768
    ADD r1, r4
    SHRI r1, 16
    JNZ r1, fri_no
    LI r1, OP_ADDI
fri_e:
    LI r2, 3
    LI r3, 0
    CALL emit_i
fri_u:
    LI r1, OP_SUB
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 3
    LI r4, 0
    CALL emit_i
fri_si:
    LI r1, 0
    POP lr
    RET
fri_no:
    LI r1, 1
    POP lr
    RET

fr_ini:                         ; TD_B, TD_N, TD_NT, FR_NE -> r1 = 0 si hay 5 ejemplos de entrenamiento o mas y hasta 3 entradas
    PUSH lr
    CALL base_mision
    ST r1, r0, TD_B
    LD r2, r1, 1
    ST r2, r0, TD_N
    LD r3, r1, 2
    ST r3, r0, TD_NT
    LD r4, r1, 3
    ADD r4, r3
    ST r4, r0, FR_NE
    SLTI r3, 5
    SLTI r2, 4
    XORI r2, 1
    OR r3, r2
    MOV r1, r3
    POP lr
    RET

td_frac:                        ; -> r1 = 0 si instalo una proporcion
    PUSH lr
    LD r1, r0, CL_SUB
    SEQI r1, 1
    JNZ r1, frz_no              ; partes de la cruz: no (no guardan como se muestra)
    CALL fr_ini
    JNZ r1, frz_no
    ST r0, r0, FR_P
    ST r0, r0, FR_SUG
    LI r1, 9999
    ST r1, r0, FR_BC
    CALL fr_todas
    JNZ r1, frz_no
    LD r1, r0, FR_BC
    LI r2, 9999
    SUB r1, r2
    JZ r1, frz_no
    LD r1, r0, TD_N
    SEQI r1, 1
    JZ r1, frz_i
    LD r1, r0, CL_SUB
    JNZ r1, frz_i
    LI r1, 1
    ST r1, r0, FR_P
    CALL fr_todas
frz_i:
    CALL fr_inst
    JNZ r1, frz_no
    LI r1, FR_B
    LI r2, FR_V
    LI r3, 7
    CALL copiar
    LD r1, r0, CL_SUB
    JNZ r1, frz_si
    LI r1, 12                   ; tras una correccion se prueba primero
    ST r1, r0, RE_ON
    LD r1, r0, FR_SUG
    JZ r1, frz_si
    LD r2, r0, RE_NH            ; hasta 4 sugerencias por sesion (contador comun con td_si)
    MOV r3, r2
    SLTI r3, 4
    JZ r3, frz_si
    ADDI r2, 1
    ST r2, r0, RE_NH
    ST r1, r0, TK_HINT
frz_si:
    LI r1, 0
    POP lr
    RET
frz_no:
    LI r1, 1
    POP lr
    RET

fr_let:                         ; r1 = 0..2: imprime a, b o c ; (tk58) con una pieza, 0 = x
    MOV r4, r1
    LD r2, r0, LP_ON
    PUSH lr
    JZ r2, frl_c
    LI r1, 120
    JZ r4, frl_x
    CALL lp_map
    JMP frl_a
frl_c:
    CALL lp_pi                  ; tk60: la pieza se muestra con las entradas del problema
frl_a:
    MOV r1, r4
    POP lr
    ADDI r1, 97
    JMP putc
frl_x:
    POP lr
    JMP putc

fr_ver:                         ; r1 = cuenta: la imprime
    PUSH lr
    ST r1, r0, FR_A
    SHRI r1, 6                  ; (a + b)*c
    ANDI r1, 3
    SEQI r1, 2
    LD r3, r0, FR_A
    SHRI r3, 2
    ANDI r3, 3
    SEQI r3, 1
    AND r1, r3
    ST r1, r0, FR_A+1
    JZ r1, frw_a
    LI r1, 40
    CALL putc
frw_a:
    LD r1, r0, FR_A
    ANDI r1, 3
    CALL fr_let
frw_l:
    LD r1, r0, FR_A
    SHRI r1, 2
    ST r1, r0, FR_A
    ANDI r1, 3
    JZ r1, frw_x
    SEQI r1, 1
    JZ r1, frw_p
    LI r1, str_drp
    CALL puts
    JMP frw_i
frw_p:
    LI r1, 42
    CALL putc
frw_i:
    LD r1, r0, FR_A
    SHRI r1, 2
    ST r1, r0, FR_A
    ANDI r1, 3
    CALL fr_let
    LD r1, r0, FR_A+1
    JZ r1, frw_l
    ST r0, r0, FR_A+1
    LI r1, 41
    CALL putc
    JMP frw_l
frw_x:
    POP lr
    RET

fr_mt:                          ; r5 = c total: imprime  m*T/d  o  (m*T + c)/d
    PUSH lr
    ST r5, r0, FR_X
    JZ r5, frm_1
    LI r1, 40
    CALL putc
frm_1:
    LD r1, r0, FR_B+3
    ST r0, r0, FR_Y
    SEQI r1, 1
    JNZ r1, frm_2
    LD r1, r0, FR_B+3
    CALL putn
    LI r1, 42
    CALL putc
    LI r1, 1
    ST r1, r0, FR_Y
frm_2:                          ; T entre parentesis si es una suma y se multiplica o se divide
    LD r1, r0, FR_X
    LD r2, r0, FR_B+4
    SEQ r1, r0
    SLTI r2, 2
    SLT r2, r1                  ; c = 0 y d > 1
    MOV r1, r2
    LD r2, r0, FR_Y
    OR r1, r2
    LD r2, r0, FR_B
    MOV r3, r2
    SEQI r2, 20
    SEQI r3, 596
    OR r2, r3
    AND r1, r2
    ST r1, r0, FR_Y
    JZ r1, frm_3
    LI r1, 40
    CALL putc
frm_3:
    LD r1, r0, FR_B
    CALL fr_ver
    LD r1, r0, FR_Y
    JZ r1, frm_4
    LI r1, 41
    CALL putc
frm_4:
    LD r1, r0, FR_X
    JZ r1, frm_5
    CALL dpp_s
    LI r1, 41
    CALL putc
frm_5:
    LD r1, r0, FR_B+4
    SEQI r1, 1
    JNZ r1, frm_6
    LI r1, 47
    CALL putc
    LD r1, r0, FR_B+4
    CALL putn
frm_6:
    POP lr
    RET

dr_frac:                        ; (dr_imprimir, DR_SHOW = 7)
    PUSH lr
    LI r1, FR_V
    CALL si_cb
    LI r1, str_dr0
    CALL puts
    CALL fr_most
    CALL putnl
    POP lr
    RET
fr_most:                        ; imprime la expresion FR_B
    PUSH lr
    LD r1, r0, FR_B+2
    JNZ r1, frs_s
    LD r1, r0, FR_B+1
    SEQI r1, 3
    JZ r1, frs_s
    LD r1, r0, FR_B+3
    JZ r1, frs_s                ; una constante
    LD r5, r0, FR_B+5           ; sin S y sumando:  m*T/d + K  o  (m*T + C)/d
    JZ r5, frs_k
    LD r1, r0, FR_B+6
    LD r2, r0, FR_B+4
    MUL r1, r2
    ADD r5, r1
    CALL fr_mt
    JMP frs_p
frs_k:
    CALL fr_mt
    LD r1, r0, FR_B+6
    CALL dpp_s
    JMP frs_p
frs_s:                          ; S + K +/- fraccion
    LD r1, r0, FR_B+1
    SEQI r1, 3
    JNZ r1, frs_n
    CALL fr_h                   ; tk57
    JZ r1, frs_s1
    JZ r2, frs_s0
    PUSH r1                     ; negativo: la otra parte primero
    LD r5, r0, FR_B+5
    CALL fr_mt
    LI r1, str_drn
    CALL puts
    POP r1
    LI r2, 0
    ST r2, r0, FR_B+3
frs_s0:
    CALL putn
    LI r1, 42
    CALL putc
frs_s1:
    LD r1, r0, FR_B+1
    ANDI r1, 1023
    CALL fr_ver
    LD r1, r0, FR_B+6
    CALL dpp_s
    JMP frs_g
frs_n:
    LD r1, r0, FR_B+6
    CALL putn
frs_g:
    LD r1, r0, FR_B+3
    JZ r1, frs_x
    LI r1, str_drp
    LD r2, r0, FR_B+2
    JZ r2, frs_h
    LI r1, str_drn
frs_h:
    CALL puts
    LD r5, r0, FR_B+5
    CALL fr_mt
frs_p:                          ; si es un porcentaje de una entrada (justo o redondeado), se dice
    LD r1, r0, FR_B
    SLTI r1, 3
    JZ r1, frs_x
    LD r1, r0, FR_B+6           ; sin nada sumado
    LD r2, r0, FR_B+1
    ADDI r2, -3
    OR r1, r2
    LD r2, r0, FR_B+2
    OR r1, r2
    JNZ r1, frs_x
    LD r2, r0, FR_B+4
    MOV r1, r2
    SLTI r1, 4
    JNZ r1, frs_x
    LI r1, 100
    MOD r1, r2
    JNZ r1, frs_x
    LD r1, r0, FR_B+5           ; c = 0, d/2 o d-1
    JZ r1, frs_q
    MOV r3, r1
    ADDI r3, 1
    SUB r3, r2
    JZ r3, frs_q
    SHRI r2, 1
    SUB r1, r2
    JNZ r1, frs_x
frs_q:
    LI r1, str_fr1
    CALL puts
    LI r1, 100
    LD r2, r0, FR_B+4
    DIV r1, r2
    LD r2, r0, FR_B+3
    MUL r1, r2
    CALL putn
    LI r1, str_fr2
    CALL puts
    LD r1, r0, FR_B
    CALL fr_let
    LD r2, r0, FR_B+5
    JZ r2, frs_c
    LI r1, str_fr3
    ADDI r2, 1
    LD r3, r0, FR_B+4
    SUB r2, r3
    JZ r2, frs_r                ; c = d-1: para arriba
    LI r1, str_fr4
frs_r:
    CALL puts
frs_c:
    LI r1, 41
    CALL putc
frs_x:
    POP lr
    RET
str_fr1:    .str "   ("
str_fr2:    .str "% de "
str_fr3:    .str ", redondeado para arriba"
str_fr4:    .str ", redondeado"

; =====================================================================
;  tk56: CONDICIONALES DE DOS EXPRESIONES
;  td_si:  si C < K: y = E1 ; si no: y = E2.   C = a, b, c, a*b, a+b  (o la condicion a < b).  E1 y E2 = lo que sabe armar
;     td_frac (S + K +/- (m*T + c)/d), y tambien las exactas (d = 1) y las constantes (m = 0).
;  Los ejemplos se ordenan por C. E1 sale de los primeros y se extiende mientras se pueda; E2, de todos los que quedan (3 o mas
;     de cada lado). Entre las C que sirven gana la de partes mas sencillas. K: donde las dos dan lo mismo (1 entrada) o el
;     numero mas redondo del hueco, y se pide un ejemplo del hueco donde E1 y E2 den distinto.
;  Si el maximo (o el minimo) de E1 y E2 ya cumple todos los ejemplos, la regla es esa: no hay corte que adivinar.
;  r1 = 0: sin partes constantes (antes de tk_dos) ; 2: con 1 entrada, una puede ser constante ; 1: tambien constantes, y un lado puede ser una constante con 2 ejemplos (al final).
; =====================================================================
.equ SI_ON,   0xFC20            ; 1 mientras td_si usa fr_* con una parte de los ejemplos
.equ SI_A,    0xFC21            ; primera posicion de la parte
.equ SI_CT,   0xFC22
.equ SI_R,    0xFC23            ; fila de si_tab
.equ SI_M,    0xFC24            ; ejemplos (con los reservados)
.equ SI_S,    0xFC25            ; largo de E1 ; primera posicion de E2
.equ SI_BC,   0xFC26            ; costo de la mejor
.equ SI_C1,   0xFC27            ; costo de E1
.equ SI_J,    0xFC28
.equ SI_LO,   0xFC29
.equ SI_HI,   0xFC2A
.equ SI_IN,   0xFC2C            ; entradas para la sugerencia
.equ SI_P1,   0xFC30            ; E1, E2, condicion, K
.equ SI_P2,   0xFC37
.equ SI_CO,   0xFC3E
.equ SI_B,    0xFC40            ; la mejor (16) y su hueco
.equ SI_BL,   0xFC50
.equ SI_BH,   0xFC51
.equ SI_V,    0xFC60            ; C de cada ejemplo
.equ SI_P,    0xFC80            ; orden
.equ TK_H2,   0xFC98            ; segunda entrada de la sugerencia + 1 (0 = la sugerencia es de 1 entrada)
.equ SI_C2,   0xFC9C            ; tk57: con 1 entrada, una de las dos partes puede ser constante
.equ SI_X,    0xFC9A            ; (si_exc)
.equ FR_KM,   0xFC9B            ; multiplicador de S << 16, en si_exc
.equ SI_AB,   0xFFFE            ; condicion a < b
.equ SI_MX,   0xFFFD            ; sin condicion: y = max(E1, E2)
.equ SI_MN,   0xFFFC            ;                y = min(E1, E2)

si_tab:     .word 0, 0, 0xFFFF
            .word 0, 0,  1, 0,  SI_AB, 2,  20, 6,  24, 6,  0xFFFF
            .word 0, 0,  1, 0,  2, 0,  0xFFFF

si_cb:                          ; r1 = expresion -> FR_B
    LI r2, FR_B
    LI r3, 7
    JMP copiar

si_exa:                         ; la fila es exacta: y = S +/- (FR_M*T + FR_X)
    PUSH lr
    LI r1, 1
    ST r1, r0, FR_DD
    LD r1, r0, FR_M
    MOV r2, r1
    SHRI r2, 16
    JNZ r2, sie_x
    LI r2, 1
    SLT r2, r1                  ; m > 1
    LD r1, r0, FR_X
    MOV r3, r1
    SLTI r3, 1
    XORI r3, 1                  ; C <> 0
    MOV r4, r2
    AND r4, r3
    JZ r4, sie_c
    LD r4, r0, FR_NE            ; dos numeros por deducir: 4 ejemplos (tk57: con 1 entrada, al final, 3, como td_rectas)
    LD r5, r0, TD_N
    SEQI r5, 1
    LD r6, r0, SI_CT
    AND r5, r6
    ADD r4, r5
    SLTI r4, 4
    JNZ r4, sie_x
sie_c:
    LD r4, r0, FR_NE            ; con 2 ejemplos, solo una constante
    SLTI r4, 3
    JZ r4, sie_d
    LD r4, r0, FR_M
    JNZ r4, sie_x
    LD r4, r0, FR_R
    LD r4, r4, 1
    SEQI r4, 3
    JZ r4, sie_x
sie_d:
    SHLI r2, 1
    SHLI r3, 2
    ADD r2, r3
    ST r0, r0, FR_G
    CALL fr_cand
sie_x:
    POP lr
    RET

si_fit:                         ; r1 = primera posicion, r2 = cuantos -> r1 = 0: FR_B, FR_BC
    PUSH lr
    ST r1, r0, SI_A
    ST r2, r0, FR_NE
    LD r3, r0, SI_CT            ; 3 ejemplos ; al final, 2 (si del otro lado hay 8 o mas)
    ADD r2, r3
    SLTI r2, 3
    JNZ r2, sif_no
    ST r0, r0, FR_P
    LI r1, 9999
    ST r1, r0, FR_BC
    CALL fr_todas
    LD r1, r0, FR_BC
    SLTI r1, 9999
    JZ r1, sif_no
    LD r1, r0, SI_CT
    LD r2, r0, SI_C2
    OR r1, r2
    JNZ r1, sif_si
    LD r1, r0, FR_B+3           ; constante: solo al final
    JNZ r1, sif_si
    LD r1, r0, FR_B+1
    SEQI r1, 3
    JNZ r1, sif_no
sif_si:
    LI r1, 0
    POP lr
    RET
sif_no:
    LI r1, 1
    POP lr
    RET

si_ok:                          ; r7 = expresion, r1 = posicion -> r1 = 0 si acierta ese ejemplo
    PUSH lr
    LD r1, r1, SI_P
    CALL td_ex
    ST r1, r0, FR_X
    MOV r2, r1
    CALL fr_pre2
    LD r2, r0, FR_X
    LD r3, r0, TD_N
    ADD r2, r3
    LD r2, r2, 0
    SUB r1, r2
    POP lr
    RET

si_orden:                       ; SI_V, SI_P para la condicion SI_CO
    PUSH lr
    LI r9, 0
srt_k:
    MOV r1, r9
    CALL td_ex
    MOV r2, r1
    LD r1, r0, SI_CO
    MOV r3, r1
    LI r4, SI_AB
    SUB r3, r4
    JNZ r3, srt_v
    LD r1, r2, 0                ; a - b, corrido
    LD r2, r2, 1
    SUB r1, r2
    LI r2, 1
    SHLI r2, 16
    ADD r1, r2
    JMP srt_g
srt_v:
    CALL fr_val
srt_g:
    ST r1, r9, SI_V
    MOV r3, r9
srt_j:
    JZ r3, srt_p
    LD r4, r3, SI_P-1
    LD r5, r4, SI_V
    MOV r2, r1
    SLT r2, r5
    JZ r2, srt_p
    ST r4, r3, SI_P
    ADDI r3, -1
    JMP srt_j
srt_p:
    ST r9, r3, SI_P
    ADDI r9, 1
    MOV r1, r9
    LD r2, r0, SI_M
    SLT r1, r2
    JNZ r1, srt_k
    POP lr
    RET

si_vp:                          ; r1 = posicion -> r1 = C de ese ejemplo
    LD r1, r1, SI_P
    LD r1, r1, SI_V
    RET

si_una:                         ; la condicion de la fila SI_R: si sirve y es mas sencilla que la mejor, queda en SI_B
    PUSH lr
    LD r1, r0, SI_R
    LD r1, r1, 0
    ST r1, r0, SI_CO
    CALL si_orden
    LI r2, 3
    LD r1, r0, SI_CT
    SUB r2, r1
siu_1:
    ST r2, r0, SI_S
    LI r1, 0
    CALL si_fit
    JZ r1, siu_2
    LD r2, r0, SI_S
    ADDI r2, 1
    MOV r1, r2
    SLTI r1, 8                  ; (tk57: hasta 7; con porcentajes de numeros chicos hay valores repetidos)
    JNZ r1, siu_1
    JMP siu_x
siu_2:                          ; E1 llega hasta donde se pueda
    LD r1, r0, FR_BC
    ST r1, r0, SI_C1
    LI r1, FR_B
    LI r2, SI_P1
    LI r3, 7
    CALL copiar
siu_3:
    LD r1, r0, SI_S
    LD r2, r0, SI_M
    SUB r2, r1
    JZ r2, siu_x                ; acierta todo: no es un condicional
    LI r7, SI_P1
    CALL si_ok
    MOV r3, r1
    LD r2, r0, SI_S
    ADDI r2, 1
    JNZ r3, siu_4
    ST r2, r0, SI_S
    JMP siu_3
siu_4:
    LI r1, 0
    CALL si_fit
    JNZ r1, siu_5
    LD r2, r0, SI_S
    ADDI r2, 1
    ST r2, r0, SI_S
    JMP siu_2
siu_5:                          ; el corte va entre dos C distintas
    LD r1, r0, SI_S
    CALL si_vp
    MOV r3, r1
    LD r1, r0, SI_S
    ADDI r1, -1
    MOV r4, r1
    CALL si_vp
    SUB r1, r3
    JNZ r1, siu_6
    ST r4, r0, SI_S
    MOV r1, r4
    SLTI r1, 2
    JZ r1, siu_5
    JMP siu_x
siu_6:
    LD r1, r0, SI_S
    LD r2, r0, SI_M
    SUB r2, r1
    MOV r3, r1                  ; un lado de 2: el otro, 8 o mas
    MOV r4, r2
    SLTI r3, 3
    SLTI r4, 8
    AND r3, r4
    JNZ r3, siu_x
    MOV r3, r1
    MOV r4, r2
    SLTI r3, 8
    SLTI r4, 3
    AND r3, r4
    JNZ r3, siu_x
    CALL si_fit
    JZ r1, siu_7
    CALL si_exc                 ; tk57: ?una tarifa que cambia solo en lo que pasa del corte?
    JNZ r1, siu_x
    JMP siu_8
siu_7:
    CALL si_gap
    JNZ r1, siu_x
    CALL si_cru
siu_8:
    LD r1, r0, SI_C2
    JZ r1, siu_9
    LD r1, r0, SI_P1+3          ; las dos constantes: no (0,0,0,1,1,1 tambien puede ser a/6)
    LD r2, r0, SI_P2+3
    OR r1, r2
    JZ r1, siu_x
siu_9:
    LD r1, r0, FR_BC
    LD r2, r0, SI_C1
    ADD r1, r2
    LD r2, r0, SI_R
    LD r2, r2, 1
    ADD r1, r2
    MOV r2, r1
    LD r3, r0, SI_BC
    SLT r2, r3
    JZ r2, siu_x
    ST r1, r0, SI_BC
    LI r1, SI_P1
    LI r2, SI_B
    LI r3, 16
    CALL copiar
    LD r1, r0, SI_LO
    ST r1, r0, SI_BL
    LD r1, r0, SI_HI
    ST r1, r0, SI_BH
siu_x:
    POP lr
    RET

si_gap:                         ; FR_B queda como E2 ; el hueco SI_LO, SI_HI -> r1 = 0 si hay
    PUSH lr
    LI r1, FR_B
    LI r2, SI_P2
    LI r3, 7
    CALL copiar
    LD r1, r0, SI_S
    CALL si_vp
    ST r1, r0, SI_HI
    LD r1, r0, SI_S
sig_7:                          ; el hueco: hasta el ultimo que E2 no acierta
    ADDI r1, -1
    ST r1, r0, SI_J
    JZ r1, sig_no
    LD r1, r0, SI_J
    LI r7, SI_P2
    CALL si_ok
    MOV r2, r1
    LD r1, r0, SI_J
    JZ r2, sig_7
    CALL si_vp
    ST r1, r0, SI_LO
    LD r1, r0, SI_CO            ; a < b: el corte es 0 (corrido, 65536)
    LI r2, SI_AB
    SUB r1, r2
    JNZ r1, sig_8
    LI r2, 1
    SHLI r2, 16
    LD r1, r0, SI_LO
    SLT r1, r2
    JZ r1, sig_no
    LD r1, r0, SI_HI
    SLT r1, r2
    JNZ r1, sig_no
sig_8:
    LI r1, 0
    POP lr
    RET
sig_no:
    LI r1, 1
    POP lr
    RET

si_cru:                         ; C es una entrada (1 o 2 en total): si E1 = E2 en algun x del hueco (con cualquier otra entrada),
    PUSH lr                     ; el corte es x: queda (x-1, x] -> r1 = 0 ; 1 si no se cruzan
    LD r1, r0, TD_N
    SLTI r1, 3
    LD r2, r0, SI_CO
    SLTI r2, 2
    AND r1, r2
    JZ r1, sic_no
    LD r8, r0, SI_LO
    LI r10, 2000
sic_l:
    ADDI r8, 1
    ADDI r10, -1
    JZ r10, sic_no
    LD r1, r0, SI_HI
    SLT r1, r8
    JNZ r1, sic_no
    LI r9, 0
sic_k:
    MOV r1, r9
    CALL td_ex
    LD r2, r1, 0
    ST r2, r0, SI_IN
    LD r2, r1, 1
    ST r2, r0, SI_IN+1
    LD r2, r0, SI_CO
    ST r8, r2, SI_IN
    LI r7, SI_P1
    LI r2, SI_IN
    CALL fr_pre2
    MOV r11, r1
    LI r7, SI_P2
    LI r2, SI_IN
    CALL fr_pre2
    SUB r1, r11
    JNZ r1, sic_l
    ADDI r9, 1
    MOV r1, r9
    LD r2, r0, SI_M
    SLT r1, r2
    JNZ r1, sic_k
    ST r8, r0, SI_HI
    ADDI r8, -1
    ST r8, r0, SI_LO
    LI r1, 0
    POP lr
    RET
sic_no:
    LI r1, 1
    POP lr
    RET

si_exc:                         ; tarifa: C = a (o b), E2 = m*a*b/d + h*b (o h*a) + K, y E1 = E2 en el corte -> r1 = 0 si hay
    PUSH lr                     ; (horas extra: a*b hasta 40, despues 2*a*b - 40*b)
    LD r1, r0, TD_N
    SEQI r1, 2
    LD r2, r0, SI_CO
    MOV r3, r2
    SLTI r3, 2
    AND r1, r3
    JZ r1, sic_no
    LD r1, r0, FR_NE
    SLTI r1, 4
    JNZ r1, sic_no
    SHLI r2, 1
    ADDI r2, si_xt
    ST r2, r0, FR_R
    ST r0, r0, FR_P
    LI r1, 200
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
six_l:                          ; h = -200 .. 199
    ST r1, r0, SI_X
    SHLI r1, 16
    ST r1, r0, FR_KM
    LI r1, 9999
    ST r1, r0, FR_BC
    CALL fr_fila
    JNZ r1, six_e
    LI r1, 2                    ; fracciones: medios, cuartos, quintos, decimos
    CALL six_d
    LI r1, 4
    CALL six_d
    LI r1, 5
    CALL six_d
    LI r1, 10
    CALL six_d
    JMP six_v
six_d:
    ST r1, r0, FR_DD
    JMP fr_den
six_e:
    SEQI r1, 2
    JZ r1, six_n
    CALL si_exa
six_v:
    LD r1, r0, FR_BC
    SLTI r1, 9999
    JZ r1, six_n
    LD r1, r0, FR_B+2           ; con signo +  y sin redondeos raros
    LD r2, r0, FR_B+5
    OR r1, r2
    JNZ r1, six_n
    CALL si_gap
    JNZ r1, six_n
    CALL si_cru
    JZ r1, six_x
six_n:
    LD r1, r0, SI_X
    ADDI r1, 1
    MOV r2, r1
    ADDI r2, -200
    JNZ r2, six_l
    LI r1, 1
six_x:
    ST r0, r0, FR_KM
    POP lr
    RET
si_xt:      .word 24, 1,  24, 0

si_dos:                         ; entradas SI_IN: r1 <> 0 si E1 y E2 dan distinto (y las dos son respuestas posibles)
    PUSH lr
    LI r7, SI_B
    LI r2, SI_IN
    CALL fr_pre2
    ST r1, r0, SI_J
    LI r7, SI_B+7
    LI r2, SI_IN
    CALL fr_pre2
    LD r2, r0, SI_J
    MOV r3, r1
    SUB r3, r2
    JZ r3, sid_n
    LI r3, 60000
    SLT r1, r3
    SLT r2, r3
    AND r1, r2
    POP lr
    RET
sid_n:
    LI r1, 0
    POP lr
    RET

si_mm:                          ; r1 = SI_MX o SI_MN si el maximo o el minimo cumple todos los ejemplos ; 0 si no
    PUSH lr
    LI r9, 0
    LI r10, 3                   ; bit 0: maximo ; bit 1: minimo
smm_l:
    MOV r1, r9
    CALL td_ex
    MOV r11, r1
    MOV r2, r1
    LI r7, SI_B
    CALL fr_pre2
    MOV r12, r1
    MOV r2, r11
    LI r7, SI_B+7
    CALL fr_pre2
    LD r2, r0, TD_N
    ADD r2, r11
    LD r2, r2, 0                ; y
    MOV r3, r1
    SLT r3, r12                 ; r1 = E2, r12 = E1: el menor en r1, el mayor en r12
    JNZ r3, smm_o
    MOV r3, r1
    MOV r1, r12
    MOV r12, r3
smm_o:
    MOV r3, r12                 ; tk57: con un negativo, el maximo sin signo no es el maximo (|a-50| salia min(50 - a, a - 50))
    SHRI r3, 31
    JNZ r3, smm_no
    SUB r12, r2
    JZ r12, smm_1
    ANDI r10, 2
smm_1:
    SUB r1, r2
    JZ r1, smm_2
    ANDI r10, 1
smm_2:
    ADDI r9, 1
    MOV r1, r9
    LD r2, r0, SI_M
    SLT r1, r2
    JNZ r1, smm_l
    LI r1, 0
    JZ r10, smm_x
    ANDI r10, 1
    LI r1, SI_MN
    ADD r1, r10
smm_x:
    POP lr
    RET
smm_no:
    LI r1, 0
    JMP smm_x

si_cie:                         ; r1 = canal, r2 = slot: termina el modulo PRO y lo instala -> r1 = 0 si vale
    PUSH lr
    PUSH r2
    MOV r4, r1
    LI r1, OP_ST
    LI r2, 1
    LI r3, 0
    CALL emit_i
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    POP r2
    JNZ r1, sic_x
    CALL td_put5
    LI r1, 0
sic_x:
    POP lr
    RET

si_inst:                        ; instala SI_B -> r1 = 0 si vale
    PUSH lr
    LI r1, 8
    ST r1, r0, DR_NEXT
    CALL si_armar
    JNZ r1, di_no
    ST r0, r0, V_DOS
    CALL evaluar
    JNZ r1, di_no
    CALL validar_prueba
    JNZ r1, di_no
    LD r1, r0, DR_NEXT
    ST r1, r0, DR_SHOW
    LI r1, 0
    POP lr
    RET
si_armar:                       ; tk59: los tres modulos de SI_B -> r1 = 0 si vale
    PUSH lr
    CALL td_limpiar
    LI r1, SI_B
    CALL si_cb
    CALL fr_code
    JNZ r1, di_no
    LI r1, CH+6
    LI r2, 0
    CALL si_cie
    JNZ r1, di_no
    LI r1, SI_B+7
    CALL si_cb
    CALL fr_code
    JNZ r1, di_no
    LI r1, CH+7
    LI r2, 1
    CALL si_cie
    JNZ r1, di_no
    ST r0, r0, PRO_N            ; c7 = si C < K: c6 ; si no: c7
    LD r1, r0, SI_B+14
    LI r2, SI_AB
    SUB r1, r2
    MOV r2, r1
    SHRI r2, 31
    JZ r2, sii_ab
    ADDI r1, 2                  ; 0: minimo ; 1: maximo
    MOV r2, r1
    SHRI r2, 31
    JNZ r2, sii_c
    LI r5, 3                    ; r3 = c6 y r2 = c7 (maximo: c7 < c6 -> c6)  o al reves en r3 < r2
    LI r6, 2
    JZ r1, sii_m
    LI r5, 2
    LI r6, 3
sii_m:
    ST r6, r0, SI_J
    MOV r2, r5
    LI r4, CH+6
    CALL sii_ld
    LD r2, r0, SI_J
    LI r4, CH+7
    CALL sii_ld
    LI r1, OP_LI                ; tk57: comparar con signo (las dos + 2^31): 2ab - 20b es negativa si a < 10
    LI r4, 32768
    LI r2, 4
    LI r3, 0
    CALL emit_i
    LI r1, OP_SHLI
    LI r4, 16
    LI r2, 4
    LI r3, 0
    CALL emit_i
    LI r2, 3
    CALL sii_ad
    LI r2, 2
    CALL sii_ad
    JMP sii_s
sii_ad:
    LI r1, OP_ADD
    LI r3, 4
    LI r4, 0
    JMP emit_i
sii_ld:
    LI r1, OP_LD
    LI r3, 0
    JMP emit_i
sii_ab:
    LI r1, 0
    LI r2, 3
    CALL fr_carga
    LI r1, 1
    LI r2, 2
    CALL fr_carga
    JMP sii_s
sii_c:
    LD r1, r0, SI_B+15
    SHRI r1, 16
    JNZ r1, di_no
    LD r1, r0, SI_B+14
    LI r2, 3
    CALL fr_carga
    LD r4, r0, SI_B+15
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL emit_i
sii_s:
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH+7
    CALL emit_i
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
    LI r1, OP_LD
    LI r2, 1
    LI r3, 0
    LI r4, CH+6
    CALL emit_i
    LI r1, CH+7
    LI r2, 2
    CALL si_cie
    JNZ r1, di_no
    POP lr
    RET

td_si:                          ; r1: ver arriba -> r1 = 0 si instalo un condicional
    PUSH lr
    MOV r2, r1
    SEQI r2, 2
    ST r2, r0, SI_C2
    LI r3, 0
    SLT r3, r1
    SUB r3, r2
    ST r3, r0, SI_CT
    CALL fr_ini
    JNZ r1, tsi_no
    LD r3, r0, FR_NE
    ST r3, r0, SI_M
    SLTI r3, 6
    JNZ r3, tsi_no
    LD r2, r0, TD_N
    LI r1, si_tab
    ADDI r2, -1
    JZ r2, tsi_f
    ADDI r1, 3
    ADDI r2, -1
    JZ r2, tsi_f
    ADDI r1, 11
tsi_f:
    ST r1, r0, SI_R
    LI r1, 1
    ST r1, r0, SI_ON
    LI r1, 9999
    ST r1, r0, SI_BC
tsi_l:
    CALL tk_reloj
    JNZ r1, tsi_e
    CALL mp_cond                ; tk62
    JNZ r1, tsi_n
    CALL si_una
tsi_n:
    LD r1, r0, SI_R
    ADDI r1, 2
    ST r1, r0, SI_R
    LD r1, r1, 0
    LI r2, 0xFFFF
    SUB r1, r2
    JNZ r1, tsi_l
tsi_e:
    ST r0, r0, SI_ON
    ST r0, r0, SI_CT
    LD r1, r0, SI_BC
    SLTI r1, 9999
    JZ r1, tsi_no
    ST r0, r0, RE_PH
    CALL si_mm
    JZ r1, tsi_c
    ST r1, r0, SI_B+14
    JMP tsi_i
tsi_c:
    LD r1, r0, SI_BL
    ST r1, r0, RE_LO
    LD r1, r0, SI_BH
    ST r1, r0, RE_HI
    LD r1, r0, SI_B+14
    LI r2, SI_AB
    SUB r1, r2
    JZ r1, tsi_i
    CALL re_corte
    LD r1, r0, RE_PK
    ST r1, r0, SI_B+15
tsi_i:
    CALL si_inst
    JNZ r1, tsi_no
    LI r1, SI_B
    LI r2, FR_V
    LI r3, 16
    CALL copiar
    LI r1, 13
    ST r1, r0, RE_ON
    LD r9, r0, RE_PH            ; un ejemplo del hueco: solo si C es una entrada, con 1 o 2 entradas
    JZ r9, tsi_si
    LD r8, r0, SI_B+14
    MOV r1, r8
    SLTI r1, 2
    JZ r1, tsi_si
    LD r1, r0, TD_N
    SLTI r1, 3
    JZ r1, tsi_si
    LD r1, r0, RE_NH
    SLTI r1, 4
    JZ r1, tsi_si
    ADDI r9, -1
    LI r10, 0
tsi_h:                          ; la otra entrada, de un ejemplo donde E1 y E2 den distinto
    MOV r1, r10
    CALL td_ex
    LD r2, r1, 0
    ST r2, r0, SI_IN
    LD r2, r1, 1
    ST r2, r0, SI_IN+1
    ST r9, r8, SI_IN
    CALL si_dos
    JNZ r1, tsi_h1
    ADDI r10, 1
    MOV r1, r10
    LD r2, r0, SI_M
    SLT r1, r2
    JNZ r1, tsi_h
    JMP tsi_si
tsi_h1:
    LD r1, r0, RE_NH
    ADDI r1, 1
    ST r1, r0, RE_NH
    LD r1, r0, SI_IN
    ADDI r1, 1
    ST r1, r0, TK_HINT
    LD r1, r0, TD_N
    SEQI r1, 1
    JNZ r1, tsi_si
    LD r1, r0, SI_IN+1
    ADDI r1, 1
    ST r1, r0, TK_H2
tsi_si:
    LI r1, 0
    POP lr
    RET
tsi_no:
    LI r1, 1
    POP lr
    RET

dr_si:                          ; (dr_imprimir, DR_SHOW = 8)
    PUSH lr
    LI r2, str_si4
    LD r1, r0, FR_V+14
    LI r3, SI_MN
    SUB r1, r3
    JZ r1, drs_m
    LI r2, str_si3
    SEQI r1, 1
    JNZ r1, drs_m
    LI r1, str_si1
    CALL puts
    LD r1, r0, FR_V+14
    LI r2, SI_AB
    SUB r2, r1
    JNZ r2, drs_c
    LI r1, 0
drs_c:
    CALL fr_ver
    LI r1, str_si2
    CALL puts
    LD r1, r0, FR_V+14
    LI r2, SI_AB
    SUB r1, r2
    JNZ r1, drs_k
    LI r1, 1
    CALL fr_let
    JMP drs_y
drs_k:
    LD r1, r0, FR_V+15
    CALL putn
drs_y:
    LI r1, str_re2
    CALL puts
    LI r1, FR_V
    CALL si_cb
    CALL fr_most
    LI r1, str_re3
    CALL puts
    LI r1, FR_V+7
    CALL si_cb
    CALL fr_most
    CALL putnl
    POP lr
    RET
drs_m:                          ; max(E1, E2)
    MOV r1, r2
    PUSH r1
    LI r1, str_dr0
    CALL puts
    POP r1
    CALL puts
    LI r1, FR_V
    CALL si_cb
    CALL fr_most
    LI r1, str_si5
    CALL puts
    LI r1, FR_V+7
    CALL si_cb
    CALL fr_most
    LI r1, 41
    CALL putc
    CALL putnl
    POP lr
    RET
str_si3:    .str "max("
str_si4:    .str "min("
str_si5:    .str ", "
str_si1:    .str "   deducida de los datos: si "
str_si2:    .str " < "

; =====================================================================
;  tk58: UNA REGLA LARGA APRENDIDA, COMO PIEZA DE OTRA
;  lp_buscar: para cada regla de LG (con las mismas entradas o menos), x = lo que da en cada ejemplo, y con x como una
;     entrada mas se prueba  y = S + K +/- (m*T + c)/d  con el motor de td_si (exactas y d comunes): x - x/10, x + 200,
;     a - x, x - x*c/100, x*c...  Un condicional sirve de pieza solo si los ejemplos usan sus dos partes (con a < 40 en
;     todos, las horas extra son a*b: la regla nueva no tiene por que tener el corte).  Gana la mas sencilla.  La cadena son los modulos de la pieza y uno mas.
; =====================================================================
.equ LP_ON,   0xFCC0            ; 1: en las cuentas, 0 = x ; 1, 2, 3 = las entradas (lp_map)
.equ LP_FIN,  0xFCC1            ; fin de las filas de lp_tab (0 = no se usa)
.equ LP_BE,   0xFCC2            ; la pieza de la mejor
.equ LP_BC,   0xFCC3
.equ LP_BS,   0xFCC4            ; la mision
.equ LP_K,    0xFCC5
.equ LP_F,    0xFCC6            ; condicional: 1 = E1 sola no alcanza, 2 = E2 sola no alcanza
.equ LP_V,    0xFCA0            ; como se muestra: DR_SHOW de la pieza, sus variables (16), la cuenta final (7)
.equ LP_M,    0xFD00            ; los ejemplos con x: [x, entradas (orden de lp_map), y]

lp_tab:     .word 0, 3,  24, 0,  0, 1,  24, 3,  1, 0                    ; con 1 entrada
            .word 0, 2,  40, 0,  40, 3,  2, 0                           ; con 2, tambien
            .word 56, 0,  56, 3                                         ; con 3, tambien
lp_id:      .word 0, 3, 0, 1, 1, 0, 0               ; la cuenta  y = x
lp_nf:      .word lp_tab, lp_tab+10, lp_tab+18, lp_tab+22

; =====================================================================
;  tk60: LA PIEZA, CON LAS ENTRADAS EN OTRO ORDEN
;  LP_P dice que entrada del problema va en cada lugar de la pieza (y de las filas de lp_tab): 2 bits por lugar, con un xor
;  del lugar, asi 0 = el mismo orden (lo que guardaban tk58 y tk59).  Con la regla ya elegida se cambian los canales que
;  leen los modulos de la pieza; en LP_V queda  DR_SHOW de la pieza | LP_P << 4.
; =====================================================================
.equ LP_P,     0xFD91
.equ LP_PI,    0xFD92           ; el orden que se prueba
.equ LP_PC,    0xFD93           ; cuantos
.equ LP_BP,    0xFD94           ; el de la mejor
.equ LP_Q,     0xFD95           ; las variables de la pieza
.equ LP_MN,    0xFD97           ; la fraccion de la pieza (x - S) en los ejemplos, + 2^31: la menor y la mayor
.equ LP_MX,    0xFD98
.equ LP_P2,    0xFD99           ; tk61: un segundo orden, despues de LP_P (0 = no hay)
.equ LP_BD,    0xFD9A           ; DR_SHOW de la base de la regla que se mira / de la regla nueva
.equ LP_R,     0xFD9B
.equ LP_SOLO,  0xFD96           ; 1: lg_regen arma solo la pieza

lp_ps:      .word 0, 5, 34, 60, 45, 54      ; abc, bac, cba, acb, bca, cab
lp_pn:      .word 0, 1, 2, 6

lp_pi:                          ; r4 = lugar (0..2) -> r4 = entrada: LP_P y despues LP_P2 (tk61) ; usa r1
    PUSH r3
    LD r1, r0, LP_P
    MOV r3, r4
    SHLI r3, 1
    SHR r1, r3
    ANDI r1, 3
    XOR r4, r1
    LD r1, r0, LP_P2
    MOV r3, r4
    SHLI r3, 1
    SHR r1, r3
    ANDI r1, 3
    XOR r4, r1
    LD r4, r4, MP_C             ; tk62: y la columna puede ser de un metodo propio
    POP r3
    RET

lp_ctx:                         ; r1 = LP_V+0: DR_SHOW de la base | LP_P << 4 | LP_P2 << 10 | entradas de la pieza << 16 -> LP_P, LP_P2, r1 = las entradas
    MOV r2, r1
    SHRI r2, 4
    ANDI r2, 63
    ST r2, r0, LP_P
    SHRI r1, 10
    MOV r2, r1
    ANDI r2, 63
    ST r2, r0, LP_P2
    SHRI r1, 6
    RET

lp_permutar:                    ; los modulos instalados leen las entradas en el orden LP_P -> r1 = 0 ; 1 si alguno las usa de otra forma
    PUSH lr
    LI r5, 0
lpq_s:
    LD r1, r5, P_EST
    JZ r1, lpq_n
    LD r6, r5, P_NC
    MOV r7, r5
    SHLI r7, 4
    ADDI r7, P_MODS
lpq_w:
    LD r2, r7, 0
    MOV r1, r2
    SHRI r1, 24
    MOV r3, r1
    SEQI r3, OP_ST
    JNZ r3, lpq_t
    SEQI r1, OP_LD
    JZ r1, lpq_k
    MOV r1, r2
    SHRI r1, 16
    ANDI r1, 15
    JNZ r1, lpq_no              ; lee con un registro: una vuelta de un bucle
    MOV r4, r2
    ANDI r4, 65535
    ADDI r4, -CH
    MOV r1, r4
    SLTI r1, 3
    JZ r1, lpq_k
    SUB r2, r4
    CALL lp_pi
    ADD r2, r4
    ST r2, r7, 0
    JMP lpq_k
lpq_t:
    ANDI r2, 65535
    ADDI r2, -CH
    LD r1, r0, MP_X             ; (3 ; tk62: con un metodo propio, el primer canal libre)
    SLT r2, r1
    JNZ r2, lpq_no              ; escribe donde esta una entrada
lpq_k:
    ADDI r7, 1
    ADDI r6, -1
    JNZ r6, lpq_w
lpq_n:
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, NSLOT
    JNZ r1, lpq_s
    LI r1, 0
    POP lr
    RET
lpq_no:
    LI r1, 1
    POP lr
    RET

lp_ej:                          ; r1 = k: el ejemplo k por la pieza instalada (sin permutar) -> r1 = x ; en LP_F, que parte no alcanza sola
    PUSH lr
    CALL td_ex
    MOV r5, r1
    LD r6, r0, TK_NIN
lpj_l:
    ADDI r6, -1
    MOV r4, r6
    CALL lp_pi
    ADD r4, r5
    LD r1, r4, 0
    ST r1, r6, RZ_X
    JNZ r6, lpj_l
    CALL rz_run
    MOV r9, r1
    LD r1, r0, LP_Q
    LD r1, r1, 1
    LI r2, RZ_X
    CALL fr_vs
    LUI r2, 32768
    ADD r2, r9
    SUB r2, r1
    LD r1, r0, LP_MN
    SLT r1, r2
    JNZ r1, lpj_a
    ST r2, r0, LP_MN
lpj_a:
    LD r1, r0, LP_MX
    SLT r1, r2
    JZ r1, lpj_b
    ST r2, r0, LP_MX
lpj_b:
    LI r10, 1
lpj_p:
    LD r7, r0, LP_Q
    MOV r1, r10
    SEQI r1, 2
    MULI r1, 7
    ADD r7, r1
    LI r2, RZ_X
    CALL fr_pre2
    SUB r1, r9
    JZ r1, lpj_1
    LD r1, r0, LP_F
    OR r1, r10
    ST r1, r0, LP_F
lpj_1:
    ADDI r10, 1
    MOV r1, r10
    SEQI r1, 3
    JZ r1, lpj_p
    MOV r1, r9
    POP lr
    RET

lp_cero:                        ; antes de recorrer los ejemplos
    ST r0, r0, LP_K
    ST r0, r0, LP_F
    ST r0, r0, LP_MX
    LI r1, 0
    ADDI r1, -1
    ST r1, r0, LP_MN
    RET
lp_vale:                        ; r1 = DR_SHOW: los ejemplos (ya recorridos por lp_ej) la usan de verdad? -> r1 = 0 si
    MOV r2, r1
    SEQI r1, 8
    JZ r1, lpv_7
    LD r1, r0, LP_F             ; un condicional: sus dos partes
    SEQI r1, 3
    XORI r1, 1
    RET
lpv_7:
    SEQI r2, 7
    JZ r2, lpv_x                ; (r1 = 0)
    LD r1, r0, LP_MX            ; tk60: una proporcion, solo si su fraccion se nota (b - b*a/100 con numeros chicos es casi b)
    LD r2, r0, LP_MN
    SUB r1, r2
    SLTI r1, 5
lpv_x:
    RET

lg_partes:                      ; la regla LG_E, instalada: los ejemplos usan de verdad su base? -> r1 = 0 si ; entra con r1 = en que orden se quiere usar una 9
    PUSH lr                     ;   al reconocer (LP_ON = 0) solo se miran los condicionales, como en tk60
    ST r1, r0, LP_P2
    ST r0, r0, LP_P
    CALL lgr_dr
    MOV r5, r1
    LD r7, r0, LG_Q
    SLTI r1, 9
    XORI r1, 1
    ST r1, r0, LP_SOLO
    JZ r1, lgq_1
    LD r6, r0, LP_P2
    LD r1, r7, 0
    CALL lp_ctx
    MOV r1, r5
    SEQI r1, 9
    JZ r1, lgq_0
    ST r6, r0, LP_P2
lgq_0:
    LD r5, r7, 0
    ANDI r5, 15
    ADDI r7, 1
lgq_1:
    ST r7, r0, LP_Q
    ST r5, r0, LP_BD
    MOV r1, r5
    SEQI r1, 8
    JNZ r1, lgq_3
    SEQI r5, 7
    LD r1, r0, LP_ON
    AND r1, r5
    JZ r1, lgq_x                ; (r1 = 0)
lgq_3:
    CALL fr_ini                 ; (con pocos ejemplos tambien: solo hacen falta TD_B, TD_N y FR_NE)
    LD r1, r0, LP_SOLO
    JZ r1, lgq_2
    CALL lg_pon
    JNZ r1, lgq_x
lgq_2:
    LD r1, r0, TK_NIN
    ST r1, r0, RZ_N
    LI r1, 7
    ST r1, r0, RZ_CH
    CALL lp_cero
    LD r1, r0, FR_NE
lgq_l:
    ADDI r1, -1
    ST r1, r0, LP_K
    CALL lp_ej
    LD r1, r0, LP_K
    JNZ r1, lgq_l
    LD r1, r0, LP_BD
    CALL lp_vale
    ST r1, r0, LP_R
    LD r2, r0, LP_SOLO
    ST r0, r0, LP_SOLO
    JZ r2, lgq_x
    CALL lg_pon                 ; otra vez entera
    LD r2, r0, LP_R
    OR r1, r2
lgq_x:
    ST r0, r0, LP_SOLO
    ST r0, r0, LP_P
    ST r0, r0, LP_P2
    POP lr
    RET

lp_buscar:                      ; -> r1 = 0 si instalo una regla con una pieza
    PUSH lr
    LD r1, r0, LG
    JZ r1, lpb_no0
    ST r1, r0, LG_LIM
    LD r1, r0, CL_SUB
    JNZ r1, lpb_no0
    CALL fr_ini
    JNZ r1, lpb_no0
    LD r1, r0, TD_B
    ST r1, r0, LP_BS
    LD r2, r0, TK_NIN
    LD r1, r2, lp_nf
    ST r1, r0, LP_FIN
    ST r2, r0, RZ_N
    LI r1, 7
    ST r1, r0, RZ_CH
    LI r1, 1
    ST r1, r0, LP_ON
    ST r1, r0, SI_ON
    ST r1, r0, SI_CT
    ST r0, r0, SI_A
    ST r0, r0, FR_P
    LI r1, 9999
    ST r1, r0, FR_BC
    LI r3, 20
lpb_i:
    ADDI r3, -1
    ST r3, r3, SI_P
    JNZ r3, lpb_i
lpb_l:
    CALL tk_reloj               ; tk59: ahora puede haber muchas mas
    JNZ r1, lpb_f
    CALL lg_prev
    JNZ r1, lpb_f
    LD r1, r0, LG_E
    LD r1, r1, 1
    MOV r2, r1
    ANDI r2, 15
    MOV r3, r2
    SLTI r3, 9
    JNZ r3, lpb_a
    SEQI r2, 10
    JNZ r2, lpb_l               ; tk61: ya son dos, una adentro de la otra
    MOV r2, r1
    SHRI r2, 8
    JZ r2, lpb_l                ; (la de adentro, solo si es una cuenta: compacta)
lpb_a:
    SHRI r1, 4
    ANDI r1, 15
    LD r2, r0, TK_NIN
    SLT r2, r1
    JNZ r2, lpb_l
    CALL lg_pon
    JNZ r1, lpb_l
    LD r1, r0, LG_Q
    ST r1, r0, LP_Q
    ST r0, r0, LP_P
    ST r0, r0, LP_PI
    LI r1, 1
    ST r1, r0, LP_PC
    LD r1, r0, LG_E             ; tk60: en otro orden, solo las que se saben mostrar asi: 0 (sus modulos), 7 y 8
    LD r1, r1, 1
    ANDI r1, 15
    JZ r1, lpb_o
    ADDI r1, -7
    SLTI r1, 3
    JZ r1, lpb_p
lpb_o:
    CALL lp_permutar            ; (con LP_P = 0 no cambia nada: solo mira si se puede)
    JNZ r1, lpb_p
    LD r1, r0, TK_NIN
    LD r1, r1, lp_pn
    ST r1, r0, LP_PC
lpb_p:
    LD r1, r0, LG_E
    LD r1, r1, 1
    ANDI r1, 15
    SEQI r1, 9
    JZ r1, lpb_9
    LI r1, LG_U+17              ; tk61: la misma regla en otro orden (y = x) no suma nada: ya se prueba su base
    LI r2, lp_id
    LI r3, 7
    CALL iguales
    JNZ r1, lpb_l
    LD r1, r0, LP_PI            ; tk61: la base de la pieza tambien se tiene que notar
    LD r1, r1, lp_ps
    CALL lg_partes
    JNZ r1, lpb_n
lpb_9:
    LD r1, r0, LP_PI
    LD r1, r1, lp_ps
    ST r1, r0, LP_P
    CALL lp_cero
lpb_k:
    LD r1, r0, LP_BS
    ST r1, r0, TD_B
    LD r1, r0, TK_NIN
    ST r1, r0, TD_N
    LD r1, r0, LP_K
    CALL lp_ej
    PUSH r1
    LD r1, r0, LP_K
    CALL td_ex
    LI r2, RZ_X
    LD r3, r0, TK_NIN
    ADDI r3, 1
    CALL copiar                 ; (la salida cae en la palabra que sigue)
    LI r1, LP_M
    ST r1, r0, TD_B
    LD r1, r0, TK_NIN
    ADDI r1, 1
    ST r1, r0, TD_N
    LD r1, r0, LP_K
    CALL td_ex
    MOV r5, r1
    POP r1
    ST r1, r5, 0
    LD r6, r0, TK_NIN
    LD r1, r6, RZ_X
    MOV r2, r5
    ADD r2, r6
    ST r1, r2, 1                ; y
lpb_e:
    MOV r4, r6
    CALL lp_map
    LD r1, r4, RZ_X
    MOV r2, r5
    ADD r2, r6
    ST r1, r2, 0
    ADDI r6, -1
    JNZ r6, lpb_e
    LD r1, r0, LP_K
    ADDI r1, 1
    ST r1, r0, LP_K
    LD r2, r0, FR_NE
    SLT r1, r2
    JNZ r1, lpb_k
    LD r1, r0, LG_E
    LD r1, r1, 1
    ANDI r1, 15
    CALL lp_vale
    JNZ r1, lpb_n
    LD r1, r0, FR_BC
    ST r1, r0, LP_BC
    CALL fr_todas
    LD r1, r0, FR_BC
    LD r2, r0, LP_BC
    SLT r1, r2
    JZ r1, lpb_n
    LD r1, r0, LG_E
    ST r1, r0, LP_BE
    LD r1, r0, LP_P
    ST r1, r0, LP_BP
lpb_n:                          ; tk60: el orden que sigue
    CALL tk_reloj
    JNZ r1, lpb_f
    LD r1, r0, LP_PI
    ADDI r1, 1
    ST r1, r0, LP_PI
    LD r2, r0, LP_PC
    SLT r1, r2
    JNZ r1, lpb_p
    JMP lpb_l
lpb_f:
    ST r0, r0, SI_ON
    ST r0, r0, SI_CT
    ST r0, r0, LP_FIN
    LD r1, r0, LP_BS
    ST r1, r0, TD_B
    LD r1, r0, TK_NIN
    ST r1, r0, TD_N
    LD r1, r0, FR_BC
    SLTI r1, 9999
    JZ r1, lpb_no
    LD r1, r0, LP_BE            ; instalar: la pieza y la cuenta final
    ST r1, r0, LG_E
    CALL lg_pon
    JNZ r1, lpb_no
    LD r1, r0, LP_BP            ; tk60
    ST r1, r0, LP_P
    JZ r1, lpb_i0
    CALL lp_permutar
    JNZ r1, lpb_no
lpb_i0:
    CALL lgr_dr
    MOV r5, r1
    SEQI r1, 9
    JNZ r1, lpb_i9
    LD r1, r0, LP_BP            ; una pieza simple: [su DR_SHOW | orden << 4, sus variables, la cuenta]
    SHLI r1, 4
    OR r5, r1
    LD r1, r0, LG_Q
    LI r2, LP_V+1
    LI r3, 16
    LI r6, 9
    JMP lpb_i1
lpb_i9:                         ; tk61: una 9: sus 24 variables, con el orden y sus entradas en la primera, y la cuenta
    LD r1, r0, LG_E
    LD r1, r1, 1
    SHRI r1, 4
    ANDI r1, 15
    SHLI r1, 6
    LD r5, r0, LP_BP
    OR r5, r1
    SHLI r5, 10
    LD r1, r0, LG_Q
    LD r2, r1, 0
    OR r5, r2
    ADDI r1, 1
    LI r2, LP_V+1
    LI r3, 23
    LI r6, 10
lpb_i1:
    ST r5, r0, LP_V
    ST r6, r0, LP_BD
    CALL copiar
    LI r1, FR_B
    LI r3, 7
    CALL copiar
    CALL lp_ultimo
    JNZ r1, lpb_no
    ST r0, r0, V_DOS
    CALL evaluar
    JNZ r1, lpb_no
    CALL validar_prueba
    JNZ r1, lpb_no
    LD r1, r0, LP_BE            ; la pieza se uso: pasa a ser la mas reciente (LG_B esta libre hasta que se guarde)
    LI r2, LG_B
    LD r3, r1, 0
    CALL copiar
    LD r7, r0, LP_BE
    CALL lg_quitar
    CALL lg_poner
    ST r0, r0, LP_ON
    ST r0, r0, LP_P
    LD r1, r0, LP_BD
    ST r1, r0, DR_SHOW
    LI r1, 14
    ST r1, r0, RE_ON
    LI r1, 0
    POP lr
    RET
lpb_no:
    ST r0, r0, LP_ON
    ST r0, r0, LP_P
    CALL td_limpiar
lpb_no0:
    LI r1, 1
    POP lr
    RET

dr_pieza:                       ; (dr_imprimir, DR_SHOW = 9 y 10)
    PUSH lr
    LD r1, r0, DR_SHOW
    ST r1, r0, LP_BD
    LD r2, r0, TK_NIN
    ST r2, r0, LP_R
    SEQI r1, 9
    MOV r2, r1
    LI r1, str_lp1
    JNZ r2, drz_1
    LI r1, str_lp3
drz_1:
    CALL puts
    LD r1, r0, LP_V
    CALL lp_ctx
    JZ r1, drz_2
    ST r1, r0, TK_NIN
drz_2:
    LD r5, r0, LP_V
    ANDI r5, 15
    ST r5, r0, DR_SHOW
    JZ r5, drz_m
    LI r1, LP_V+1
    CALL lg_vars
    CALL dr_imprimir
    JMP drz_y
drz_m:                          ; la pieza se muestra por sus modulos (los prendidos, menos el ultimo)
    LI r1, 0
drz_l:
    ST r1, r0, LP_K
    LI r2, 0                    ; ?hay otro despues?
    MOV r3, r1
drz_h:
    ADDI r3, 1
    MOV r4, r3
    SLTI r4, NSLOT
    JZ r4, drz_i
    LD r4, r3, P_EST
    OR r2, r4
    JMP drz_h
drz_i:
    JZ r2, drz_y
    LD r2, r1, P_EST
    JZ r2, drz_n
    CALL imprimir_modulo
drz_n:
    LD r1, r0, LP_K
    ADDI r1, 1
    JMP drz_l
drz_y:
    LI r1, LP_V+17
    CALL drz_e
    LD r1, r0, LP_R
    ST r1, r0, TK_NIN
    LD r1, r0, LP_BD
    ST r1, r0, DR_SHOW
    SEQI r1, 10
    JZ r1, drz_x
    CALL lp_afuera
    LI r1, LP_V+24
    CALL drz_e
drz_x:
    ST r0, r0, LP_P
    ST r0, r0, LP_P2
    POP lr
    RET
drz_e:                          ; r1 = una cuenta final: la muestra
    PUSH lr
    PUSH r1
    LI r1, str_lp2
    CALL puts
    POP r1
    CALL si_cb
    LI r1, 1
    ST r1, r0, LP_ON
    CALL fr_most
    ST r0, r0, LP_ON
    CALL putnl
    POP lr
    RET
str_lp1:    .str "   uso una regla que ya sabia (x = lo que da esta):\n"
str_lp2:    .str "   y con eso: y = "
str_lp3:    .str "   uso una regla que ya sabia y que usa otra (x = lo que da la cuenta de arriba):\n"


; =====================================================================
;  tk53: LA REGLA SE RECUERDA TAL COMO SE ENCONTRO.  Si una regla confirmada no entra en P_RLIB (1-2 entradas y 1-2
;  pasos), se guardan sus modulos y las variables con que se muestra, en PERS+672..799 (en el modo teclado no se usaba).
;  LG = palabras usadas (0..127); desde LG_D, las reglas seguidas, de la que hace mas que no se usa a la mas reciente:
;     (tk59: o compacta, ver lg_compacta)
;     [largo total, como se muestra (DR_SHOW) | entradas << 4, largo - 1 de los 8 slots (4 bits cada uno; 0 = apagado),
;      modulos..., variables...]
;  Si no hay lugar se olvidan las primeras.  Al buscar, despues de P_RLIB, se prueban de la mas reciente a la mas vieja:
;  cada modulo pasa por verificar antes de correr y la regla tiene que cumplir todos los ejemplos y los reservados.
; =====================================================================
.equ LG,       PERS+672
.equ LG_D,     PERS+673
.equ LG_CAP,   127
.equ LG_B,     0xFA00           ; la regla instalada, armada para guardar (hasta 3 + 8 x 16 + 24 = 155 palabras: 0xFA00..0xFA9A)
.equ LG_HIT,   0xFAA0           ; 1 = la regla instalada salio de aca (al salir no se le busca forma corta)
.equ LG_LIM,   0xFAA1
.equ LG_E,     0xFAA2
.equ LG_S,     0xFAA3
.equ LG_Q,     0xFAA4
.equ LG_OLV,   0xFAA5

LG_V:       .word 0, 0, 0, 0                    ; variables de cada DR_SHOW: 0 (se muestra por sus modulos)
            .word DR_M1, 4, DR_MD, 1            ; 1 td_dir (M1, M2, P, C ; MD)
            .word PC0, 5, 0, 0                  ; 2 td_poly
            .word 0, 0, 0, 0
            .word Q3_M0, 7, 0, 0                ; 4 td_q3
            .word DQ_I, 5, 0, 0                 ; 5 td_per
            .word 0, 0, 0, 0                    ; 6 (era td_rectas: tk54..tk56)
            .word FR_V, 7, 0, 0                 ; 7 td_frac (tk55)
            .word FR_V, 16, 0, 0                ; 8 td_si (tk56)
            .word LP_V, 24, 0, 0                ; 9 una regla aprendida como pieza (tk58)
            .word LP_V, 31, 0, 0                ; 10 la pieza tambien tiene una pieza (tk61)

; =====================================================================
;  tk59: LA MISMA MEMORIA, MAS REGLAS.  Las reglas que salen de una cuenta (DR_SHOW 7 y 8, y 9 si su pieza es 7 u 8) se
;  guardan sin sus modulos: los modulos se arman otra vez con la cuenta (las mismas rutinas que la instalaron), y pasan por
;  verificar y por todos los ejemplos como siempre.  Tampoco se guardan los ceros:
;     [largo total, DR_SHOW | entradas << 4 | mapa << 8 (bit i: la variable i no es 0), variables que no son 0...]
;  Sin mapa (0) es la forma de siempre.  tk58 lee estas reglas como de otra cantidad de entradas: no las usa y no se pierden.
; =====================================================================
.equ LG_U,     0xFDA0           ; las 24 (31 si DR_SHOW es 10) variables de una compacta, abiertas
.equ LG_T,     0xFDC0           ; copia de FR_B (7), LP_ON, LP_P, LP_P2 y TK_NIN mientras se arma

lg_compacta:                    ; LG_B: si se puede, queda compacta
    PUSH lr
    LD r5, r0, LG_B+1
    MOV r1, r5
    SHRI r1, 8
    JNZ r1, lgk_x               ; ya lo es
    ANDI r5, 15
    MOV r7, r5
    MOV r2, r5
    SHLI r2, 2
    LD r3, r2, LG_V+1           ; cuantas variables, al final
    LD r6, r0, LG_B
    ADDI r6, LG_B
    SUB r6, r3
    MOV r1, r5
    SLTI r1, 9
    JNZ r1, lgk_1
    LD r5, r6, 0                ; la pieza (la base, si hay dos)
    ANDI r5, 15
lgk_1:
    MOV r1, r5
    ADDI r1, -7
    SLTI r1, 2
    JZ r1, lgk_x
    SLTI r7, 9
    SEQI r5, 8
    OR r7, r5
    JNZ r7, lgk_2               ; 9 o 10 con pieza 7: sus variables son 7, lo que sigue hasta 16 no es nada
    LI r2, 9
lgk_z:
    ADDI r2, -1
    MOV r1, r6
    ADD r1, r2
    ST r0, r1, 8
    JNZ r2, lgk_z
lgk_2:
    LI r2, LG_B+2
    LI r4, 256
    LI r5, 0
    MOV r8, r3
    LI r3, 24
    MOV r1, r8
    SEQI r1, 31
    JNZ r1, lgk_l               ; tk61: DR_SHOW 10: la segunda cuenta final va aparte, entera
    MOV r3, r8
lgk_l:
    LD r1, r6, 0
    JZ r1, lgk_n
    ST r1, r2, 0
    ADDI r2, 1
    OR r5, r4
lgk_n:
    SHLI r4, 1
    ADDI r6, 1
    ADDI r3, -1
    JNZ r3, lgk_l
    SEQI r8, 31
    JZ r8, lgk_3
    MOV r1, r6
    LI r3, 7
    CALL copiar
lgk_3:
    ST r0, r2, 0
    LD r1, r0, LG_B+1
    OR r1, r5
    ST r1, r0, LG_B+1
    LI r1, LG_B
    SUB r2, r1
    MOV r1, r2
    SLTI r1, 4                  ; (lg_cargar pide 4 o mas)
    JZ r1, lgk_4
    LI r2, 4
lgk_4:
    ST r2, r0, LG_B
lgk_x:
    POP lr
    RET

lg_regen:                       ; LG_E compacta: LG_Q = sus variables (LG_U) y los modulos, armados con la cuenta -> r1 = 0 si vale
    PUSH lr
    LD r4, r0, LG_E
    LD r5, r4, 1
    SHRI r5, 8
    LI r2, LG_U
    ST r2, r0, LG_Q
    LI r3, 24
lgr_l:
    ST r0, r2, 0
    MOV r1, r5
    ANDI r1, 1
    JZ r1, lgr_n
    LD r1, r4, 2
    ST r1, r2, 0
    ADDI r4, 1
lgr_n:
    SHRI r5, 1
    ADDI r2, 1
    ADDI r3, -1
    JNZ r3, lgr_l
    MOV r1, r4                  ; tk61: si es una 10, la segunda cuenta
    ADDI r1, 2
    LI r3, 7
    CALL copiar
    LI r1, FR_B                 ; lp_buscar tiene ahi su mejor cuenta
    LI r2, LG_T
    LI r3, 7
    CALL copiar
    LD r1, r0, LP_ON
    ST r1, r2, 0
    LD r1, r0, LP_P
    ST r1, r2, 1
    LD r1, r0, LP_P2
    ST r1, r2, 2
    LD r1, r0, TK_NIN
    ST r1, r2, 3
    ST r0, r0, LP_ON
    CALL lgr_dr
    MOV r5, r1
    LI r1, LG_U
    MOV r2, r5
    SLTI r2, 9
    JNZ r2, lgr_1
    LD r5, r0, LG_U
    ANDI r5, 15
    ADDI r1, 1
lgr_1:
    SEQI r5, 8
    JNZ r5, lgr_8
    CALL si_cb
    CALL td_limpiar
    CALL lp_ultimo              ; (en el slot 0)
    JMP lgr_2
lgr_8:
    LI r2, SI_B
    LI r3, 16
    CALL copiar
    CALL si_armar
lgr_2:
    JNZ r1, lgr_x
    CALL lgr_dr
    SLTI r1, 9
    LD r2, r0, LP_SOLO          ; tk60
    OR r1, r2
    JNZ r1, lgr_s
    LD r1, r0, LG_U
    CALL lp_ctx
    JNZ r1, lgr_3
    LD r1, r0, LG_E             ; (una 9: las suyas)
    LD r1, r1, 1
    SHRI r1, 4
    ANDI r1, 15
lgr_3:
    ST r1, r0, TK_NIN           ; tk61: las cuentas de una pieza se arman con las entradas con que se aprendio
    CALL lp_permutar
    JNZ r1, lgr_x
    LI r1, 1
    ST r1, r0, LP_ON
    LI r1, LG_U+17
    CALL si_cb
    CALL lp_ultimo
    JNZ r1, lgr_x
    CALL lgr_dr
    SEQI r1, 10
    JZ r1, lgr_s
    CALL lp_afuera
    LD r1, r0, LG_T+10
    ST r1, r0, TK_NIN
    LI r1, LG_U+24
    CALL si_cb
    CALL lp_ultimo
lgr_x:
    PUSH r1
    LI r1, LG_T
    CALL si_cb
    LD r2, r1, 0                ; (copiar deja r1 en LG_T+7)
    ST r2, r0, LP_ON
    LD r2, r1, 1
    ST r2, r0, LP_P
    LD r2, r1, 2
    ST r2, r0, LP_P2
    LD r2, r1, 3
    ST r2, r0, TK_NIN
    POP r1
    POP lr
    RET
lgr_s:
    LI r1, 0
    JMP lgr_x
lgr_dr:                         ; -> r1 = DR_SHOW de LG_E
    LD r1, r0, LG_E
    LD r1, r1, 1
    ANDI r1, 15
    RET
lp_afuera:                      ; de la cuenta de adentro a la de afuera: queda solo el segundo orden
    LD r1, r0, LP_P2
    ST r1, r0, LP_P
    ST r0, r0, LP_P2
    RET

lp_ultimo:                      ; el modulo de FR_B, en el slot que sigue al ultimo usado -> r1 = 0 si vale
    PUSH lr
    CALL fr_code
    JNZ r1, lpu_x
    LI r2, NSLOT
lpu_s:
    ADDI r2, -1
    MOV r1, r2
    ADDI r1, 1
    JZ r1, lpu_0
    LD r1, r2, P_EST
    JZ r1, lpu_s
lpu_0:
    ADDI r2, 1
    MOV r1, r2
    SEQI r1, NSLOT
    JNZ r1, lpu_x
    LI r1, CH+7
    CALL si_cie
lpu_x:
    POP lr
    RET

lg_convertir:                   ; las reglas que tk53..tk58 guardaron con sus modulos, a la forma compacta (en el mismo orden)
    PUSH lr
    LD r1, r0, LG
lgx_l:
    JZ r1, lgx_x
    LD r3, r0, LG_D
    SUB r1, r3
    ST r1, r0, LG_S
    LI r1, LG_D
    LI r2, LG_B
    CALL copiar
    CALL lg_compacta
    LI r7, LG_D
    CALL lg_quitar
    CALL lg_poner
    LD r1, r0, LG_S
    JMP lgx_l
lgx_x:
    POP lr
    RET

lg_armar:                       ; la regla instalada -> LG_B ; r1 = largo (0 = no se puede)
    PUSH lr
    LI r5, 0
    LI r6, LG_B+3
    LI r7, 0
lga_l:
    LD r3, r5, P_EST
    JZ r3, lga_n
    LD r3, r5, P_NC
    MOV r2, r5
    SHLI r2, 2
    MOV r1, r3
    ADDI r1, -1
    SHL r1, r2
    OR r7, r1
    MOV r1, r5
    SHLI r1, 4
    ADDI r1, P_MODS
    MOV r2, r6
    CALL copiar
    MOV r6, r2
lga_n:
    ADDI r5, 1
    MOV r1, r5
    SLTI r1, NSLOT
    JNZ r1, lga_l
    JZ r7, lga_no
    ST r7, r0, LG_B+2
    LD r1, r0, DR_SHOW
    MOV r2, r1
    SLTI r2, 11
    JZ r2, lga_no               ; tk54: una forma de mostrarse que LG_V no tiene
    LD r2, r0, TK_NIN
    SHLI r2, 4
    OR r2, r1
    ST r2, r0, LG_B+1
    MOV r5, r1
    SHLI r5, 2
    LD r1, r5, LG_V
    LD r3, r5, LG_V+1
    MOV r2, r6
    CALL copiar
    LD r1, r5, LG_V+2
    LD r3, r5, LG_V+3
    CALL copiar
    LI r1, LG_B
    SUB r2, r1
    ST r2, r0, LG_B
    CALL lg_compacta            ; tk59
    LD r1, r0, LG_B
    MOV r2, r1
    SLTI r2, LG_CAP+1
    JZ r2, lga_no               ; no entra ni sola
    POP lr
    RET
lga_no:
    LI r1, 0
    POP lr
    RET

lg_quitar:                      ; r7 = una regla de LG: se saca y se juntan las que siguen
    PUSH lr
    LD r5, r7, 0
    LD r3, r0, LG
    LI r1, LG_D
    ADD r3, r1
    MOV r1, r7
    ADD r1, r5
    SUB r3, r1
    MOV r2, r7
    CALL copiar
    LD r1, r0, LG
    SUB r1, r5
    ST r1, r0, LG
    POP lr
    RET

lg_poner:                       ; LG_B al final (la mas reciente)
    PUSH lr
    LD r2, r0, LG
    LD r3, r0, LG_B
    MOV r1, r2
    ADD r1, r3
    ST r1, r0, LG
    LI r1, LG_D
    ADD r2, r1
    LI r1, LG_B
    CALL copiar
    POP lr
    RET

lg_guardar:                     ; guarda (o pone como la mas reciente) la regla instalada -> r1 = 0 si lo hizo y aviso
    PUSH lr
    CALL lg_armar
    JZ r1, lgg_no
    LI r7, LG_D
lgg_b:                          ; ¿ya estaba?
    LD r8, r0, LG
    LI r1, LG_D
    ADD r8, r1                  ; fin
    MOV r1, r7
    SLT r1, r8
    JZ r1, lgg_l
    MOV r1, r7
    LI r2, LG_B
    LD r3, r0, LG_B
    LD r4, r7, 0
    SUB r4, r3
    JNZ r4, lgg_n
    CALL iguales
    JNZ r1, lgg_d
lgg_n:
    LD r1, r7, 0
    ADD r7, r1
    JMP lgg_b
lgg_d:
    LD r1, r7, 0
    ADD r1, r7
    SUB r1, r8
    JZ r1, lgg_a                ; ya era la mas reciente
    CALL lg_quitar
    CALL lg_poner
    CALL tk_escribir
lgg_a:
    LI r1, str_rl1
    CALL puts
    LI r1, 0
    POP lr
    RET
lgg_l:
    ST r0, r0, LG_OLV
lgg_o:                          ; lugar: se olvidan las que hace mas que no se usan
    LD r1, r0, LG
    LD r2, r0, LG_B
    ADD r1, r2
    SLTI r1, LG_CAP+1
    JNZ r1, lgg_p
    LI r7, LG_D
    CALL lg_quitar
    LI r1, 1
    ST r1, r0, LG_OLV
    JMP lgg_o
lgg_p:
    CALL lg_poner
    CALL tk_escribir
    LD r1, r0, LG_OLV
    JZ r1, lgg_m
    LI r1, str_rl2
    CALL puts
lgg_m:
    LI r1, str_tkp3
    CALL puts
    CALL tk_contar
    CALL putn
    LI r1, str_tkp4
    CALL puts
    LI r1, 0
    POP lr
    RET
lgg_no:
    LI r1, 1
    POP lr
    RET

lg_cargar:                      ; (tk_iniciar) recupera LG del disco; si los largos no cierran, queda vacia
    PUSH lr
    LI r1, TKLD+672
    LI r2, LG
    LI r3, 128
    CALL copiar
    LD r1, r0, LG
    LI r2, LG_CAP
    SLT r2, r1
    JNZ r2, lgc_no
    LI r2, 0
lgc_l:
    LD r3, r0, LG
    SUB r3, r2                  ; lo que falta
    JZ r3, lgc_x
    LD r1, r2, LG_D
    ADD r2, r1
    SLT r3, r1
    JNZ r3, lgc_no              ; se pasa del final
    SLTI r1, 4
    JZ r1, lgc_l
lgc_no:
    ST r0, r0, LG
lgc_x:
    CALL lg_convertir           ; tk59
    POP lr
    RET

lg_memoria:                     ; (de tk_memoria, con la cadena copiada en MF_BK) -> r1 = 0 si quedo instalada una que cumple todo
    PUSH lr
    LD r1, r0, LG
    ST r1, r0, LG_LIM
lgm_l:
    CALL lg_prev
    JNZ r1, lgm_no
    LD r1, r0, LG_E
    LD r1, r1, 1
    SHRI r1, 4
    ANDI r1, 15
    LD r2, r0, TK_NIN
    SUB r1, r2
    JNZ r1, lgm_l               ; otra cantidad de entradas
    CALL lg_pon
    JNZ r1, lgm_l
    CALL evaluar
    JNZ r1, lgm_l
    CALL validar_prueba
    JNZ r1, lgm_l
    LI r1, 0
    CALL lg_partes              ; tk60
    JNZ r1, lgm_l
    LD r4, r0, LG_E             ; sirve: vuelve tambien lo que hace falta para mostrarla
    LD r5, r4, 1
    ANDI r5, 15
    ST r5, r0, DR_SHOW
    LD r1, r0, LG_Q
    CALL lg_vars
    LI r1, 1
    ST r1, r0, LG_HIT
    LI r1, 0
    POP lr
    RET
lgm_no:
    LI r1, 1
    POP lr
    RET

lg_vars:                        ; r1 = de donde, r5 = como se muestra: las variables a su lugar
    PUSH lr
    SHLI r5, 2
    LD r2, r5, LG_V
    LD r3, r5, LG_V+1
    CALL copiar
    LD r2, r5, LG_V+2
    LD r3, r5, LG_V+3
    CALL copiar
    POP lr
    RET

lg_prev:                        ; LG_E = la ultima regla que termina en LG_LIM (y LG_LIM = donde empieza) ; r1 = 1 si no hay mas
    LD r2, r0, LG_LIM
    LI r1, 1
    JZ r2, lgv_x
    LI r1, 0
lgm_b:
    MOV r4, r1
    LD r3, r1, LG_D
    ADD r1, r3
    MOV r3, r1
    SUB r3, r2
    JNZ r3, lgm_b
    ST r4, r0, LG_LIM
    ADDI r4, LG_D
    ST r4, r0, LG_E
    LI r1, 0
lgv_x:
    RET

lg_pon:                         ; instala los modulos de LG_E (LG_Q queda en sus variables) -> r1 = 0 si todo cierra
    LD r4, r0, LG_E
    LD r1, r4, 1
    SHRI r1, 8
    JNZ r1, lg_regen            ; tk59
    PUSH lr
    LD r1, r4, 1
    ANDI r1, 15
    SLTI r1, 11
    JZ r1, lgp_no
    LI r3, NSLOT
lgm_c:
    ADDI r3, -1
    ST r0, r3, P_EST
    ST r0, r3, P_NC
    JNZ r3, lgm_c
    ST r0, r0, LG_S
    ADDI r4, 3
    ST r4, r0, LG_Q
lgm_s:                          ; cada modulo: verificar, copiar y activar
    LD r1, r0, LG_E
    LD r2, r1, 2
    LD r1, r0, LG_S
    SHLI r1, 2
    SHR r2, r1
    ANDI r2, 15
    JZ r2, lgm_n
    ADDI r2, 1
    ST r2, r0, MF_W
    LD r1, r0, LG_Q
    CALL verificar
    JNZ r1, lgp_no
    LD r5, r0, LG_S
    LD r3, r0, MF_W
    LI r1, 1
    ST r1, r5, P_EST
    ST r3, r5, P_NC
    MOV r2, r5
    SHLI r2, 4
    ADDI r2, P_MODS
    LD r1, r0, LG_Q
    CALL copiar
    ST r1, r0, LG_Q
lgm_n:
    LD r1, r0, LG_S
    ADDI r1, 1
    ST r1, r0, LG_S
    SLTI r1, NSLOT
    JNZ r1, lgm_s
    LD r4, r0, LG_E             ; el largo tiene que cerrar: modulos + variables
    LD r5, r4, 1
    ANDI r5, 15
    SHLI r5, 2
    LD r1, r0, LG_Q
    LD r2, r5, LG_V+1
    ADD r1, r2
    LD r2, r5, LG_V+3
    ADD r1, r2
    SUB r1, r4
    LD r2, r4, 0
    SUB r1, r2
    JNZ r1, lgp_no
    POP lr
    RET
lgp_no:
    LI r1, 1
    POP lr
    RET

; =====================================================================
;  tk52: LA FORMA CORTA PARA GUARDAR SE BUSCA ENTERA Y DIRECTA (reemplaza a tk_recadena).  La regla deducida por
;  td_dir (modulo, xor) o td_per (tabla) no tiene la plantilla que se guarda.  Se prueban TODAS las formas de 1 y
;  2 pasos  cS OP v ; c7 OP w  (OP = las 12 de la ALU; v, w = una entrada, 0..15 o una constante de la regla deducida)
;  contra la propia regla en 32 puntos (0..15 y 16 mayores, hasta 59999); la que coincide pasa por verificar, evaluar y
;  validar_prueba.  Los valores se calculan aca mismo (rc_alu), sin armar cada candidato: unos pocos millones de pasos
;  contra 50-500.  El orden es fijo: la misma regla da siempre la misma forma.
; =====================================================================
.equ RC_J,    0xF6B0
.equ RC_NO,   0xF6B1            ; operandos (entradas y constantes)
.equ RC_D,    0xF6B2            ; 0 = un paso, 1 = dos
.equ RC_S,    0xF6B3            ; paso A: entrada, operacion (0..11), operando
.equ RC_AO,   0xF6B4
.equ RC_AP,   0xF6B5
.equ RC_BO,   0xF6B6            ; paso B: operacion, operando
.equ RC_BP,   0xF6B7
.equ RC_K,    0xF6C0            ; constante de cada operando (las entradas no la usan)
.equ RC_T,    0xF700            ; la regla en los 32 puntos
.equ RC_VA,   0xF720            ; el paso A en los 32 puntos
.equ RC_V,    0xF740            ; cada operando en los 32 puntos (hasta 22 x 32: 0xF740..0xF9FF)

RC_PTS:     .word 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
            .word 23, 29, 46, 64, 100, 137, 255, 777, 1000, 4095, 10007, 20011, 33333, 50000, 59999, 45678

rc_alu:                         ; r1 = r1 OP r2 (2 palabras cada una, en el orden de los opcodes 4..15)
    ADD r1, r2
    RET
    SUB r1, r2
    RET
    MUL r1, r2
    RET
    AND r1, r2
    RET
    OR r1, r2
    RET
    XOR r1, r2
    RET
    SHL r1, r2
    RET
    SHR r1, r2
    RET
    MOD r1, r2
    RET
    SLT r1, r2
    RET
    SEQ r1, r2
    RET
    DIV r1, r2
    RET

rc_col:                         ; r1 = operando -> r5 = su columna
    MOV r5, r1
    SHLI r5, 5
    LI r2, RC_V
    ADD r5, r2
    RET

rc_cte:                         ; r1 = constante: se agrega si esta en 0..65535 y no estaba
    PUSH lr
    LI r2, 65535
    MOV r3, r2
    SLT r3, r1
    JNZ r3, rck_x
    LD r2, r0, RC_NO
    LD r3, r0, RZ_N
rck_b:
    MOV r4, r3
    SLT r4, r2
    JZ r4, rck_n
    LD r4, r3, RC_K
    SUB r4, r1
    JZ r4, rck_x
    ADDI r3, 1
    JMP rck_b
rck_n:
    ST r1, r2, RC_K
    MOV r3, r2
    ADDI r3, 1
    ST r3, r0, RC_NO
    MOV r3, r1
    MOV r1, r2
    CALL rc_col
    LI r4, 32
rck_l:
    ST r3, r5, 0
    ADDI r5, 1
    ADDI r4, -1
    JNZ r4, rck_l
rck_x:
    POP lr
    RET

rc_igual:                       ; RC_VA OP(r6) columna r5 == RC_T en los 32 puntos -> r1 = 0
    PUSH lr
    LI r4, 31
rci_l:
    LD r1, r4, RC_VA
    MOV r3, r5
    ADD r3, r4
    LD r2, r3, 0
    CALLR r6
    LD r2, r4, RC_T
    SUB r1, r2
    JNZ r1, rci_x
    ADDI r4, -1
    MOV r3, r4
    ADDI r3, 1
    JNZ r3, rci_l
rci_x:
    POP lr
    RET

rc_op:                          ; r1 = operacion (0..11) -> r6 = su rutina
    SHLI r1, 1
    ADDI r1, rc_alu
    MOV r6, r1
    RET

rc_directa:                     ; -> r1 = 0 si quedo instalada la forma corta (la original en RM_BK, RM_OK = 1); r1 = 1 si no (intacta)
    PUSH lr
    LD r1, r0, TK_NIN
    ST r1, r0, RZ_N
    ST r1, r0, RC_NO
    ADDI r1, -1
    SLTI r1, 2
    JZ r1, rcd_n1               ; solo se guardan reglas de 1 o 2 entradas
    LI r1, 7
    ST r1, r0, RZ_CH
    LI r4, 32                   ; columnas de las entradas y la regla en cada punto
rcd_p:
    ADDI r4, -1
    ST r4, r0, RC_J
    LD r1, r4, RC_PTS
    ST r1, r4, RC_V
    ST r1, r0, RZ_X
    LD r2, r0, RZ_N
    ADDI r2, -1
    JZ r2, rcd_p1
    MOV r1, r4                  ; la segunda entrada recorre los mismos puntos en otro orden
    MULI r1, 7
    ADDI r1, 5
    ANDI r1, 31
    LD r1, r1, RC_PTS
    ST r1, r4, RC_V+32
    ST r1, r0, RZ_X+1
rcd_p1:
    CALL rz_run
    LD r4, r0, RC_J
    ST r1, r4, RC_T
    JNZ r4, rcd_p
rcd_k:                          ; constantes 0..15 y las de la regla deducida (la tabla: su periodo y su base)
    LD r1, r0, RC_J
    CALL rc_cte
    LD r1, r0, RC_J
    ADDI r1, 1
    ST r1, r0, RC_J
    SLTI r1, 16
    JNZ r1, rcd_k
    LD r1, r0, DR_SHOW
    SEQI r1, 5
    JZ r1, rcd_kd
    LD r1, r0, PER_K
    CALL rc_cte
    LD r1, r0, PER_M
    CALL rc_cte
    JMP rcd_k2
rcd_kd:
    LD r1, r0, DR_M1
    CALL rc_cte
    LD r1, r0, DR_M2
    CALL rc_cte
    LD r1, r0, DR_C
    CALL rc_cte
    LD r1, r0, DR_P
    CALL rc_cte
rcd_k2:
    LI r1, P_EST
    LI r2, RM_BK
    LI r3, 160
    CALL copiar
    ST r0, r0, RC_D
rcd_d:
    ST r0, r0, RC_S
rcd_s:
    ST r0, r0, RC_AO
rcd_o:
    ST r0, r0, RC_AP
rcd_a:
    LD r1, r0, RC_AP            ; el paso A en los 32 puntos
    CALL rc_col
    MOV r7, r5
    LD r1, r0, RC_AO
    CALL rc_op
    LD r1, r0, RC_S
    CALL rc_col
    LI r4, 0
rcd_v:
    LD r1, r5, 0
    LD r2, r7, 0
    CALLR r6
    ST r1, r4, RC_VA
    ADDI r5, 1
    ADDI r7, 1
    ADDI r4, 1
    MOV r1, r4
    SLTI r1, 32
    JNZ r1, rcd_v
    LD r1, r0, RC_D
    JNZ r1, rcd_b
    LI r4, 31                   ; un solo paso: ¿ya es la regla?
rcd_u:
    LD r1, r4, RC_VA
    LD r2, r4, RC_T
    SUB r1, r2
    JNZ r1, rcd_an
    ADDI r4, -1
    MOV r1, r4
    ADDI r1, 1
    JNZ r1, rcd_u
    CALL rc_poner
    JZ r1, rcd_si
    JMP rcd_an
rcd_b:
    ST r0, r0, RC_BO
rcd_bo:
    ST r0, r0, RC_BP
    LD r1, r0, RC_BO
    CALL rc_op
    LI r5, RC_V
rcd_bp:
    CALL rc_igual
    JNZ r1, rcd_bn
    CALL rc_poner
    JZ r1, rcd_si
    LD r1, r0, RC_BO            ; (rc_poner usa los registros)
    CALL rc_op
    LD r1, r0, RC_BP
    CALL rc_col
rcd_bn:
    ADDI r5, 32
    LD r1, r0, RC_BP
    ADDI r1, 1
    ST r1, r0, RC_BP
    LD r2, r0, RC_NO
    SLT r1, r2
    JNZ r1, rcd_bp
    LD r1, r0, RC_BO
    ADDI r1, 1
    ST r1, r0, RC_BO
    SLTI r1, 12
    JNZ r1, rcd_bo
rcd_an:
    LD r1, r0, RC_AP
    ADDI r1, 1
    ST r1, r0, RC_AP
    LD r2, r0, RC_NO
    SLT r1, r2
    JNZ r1, rcd_a
    LD r1, r0, RC_AO
    ADDI r1, 1
    ST r1, r0, RC_AO
    SLTI r1, 12
    JNZ r1, rcd_o
    LD r1, r0, RC_S
    ADDI r1, 1
    ST r1, r0, RC_S
    LD r2, r0, RZ_N
    SLT r1, r2
    JNZ r1, rcd_s
    LD r1, r0, RC_D
    ADDI r1, 1
    ST r1, r0, RC_D
    SLTI r1, 2
    JNZ r1, rcd_d
rcd_n1:
    LI r1, 1
    POP lr
    RET
rcd_si:
    LI r1, 1
    ST r1, r0, RM_OK            ; rl_mas la guarda y rl_vuelve repone la original
    LI r1, 0
    POP lr
    RET

rc_imm:                         ; r1 = operando -> r3 = OP_LD | OP_LI, r4 = imm (no toca r2 ni r5)
    LD r4, r0, RZ_N
    MOV r3, r1
    SLT r3, r4
    JZ r3, rcm_k
    ADDI r1, CH
    MOV r4, r1
    LI r3, OP_LD
    RET
rcm_k:
    LD r4, r1, RC_K
    LI r3, OP_LI
    RET

rc_poner:                       ; instala la forma encontrada -> r1 = 0 si pasa verificar y todos los ejemplos; si no, repone la original
    PUSH lr
    LI r3, NSLOT
rcp_c:
    ADDI r3, -1
    ST r0, r3, P_EST
    JNZ r3, rcp_c
    LD r2, r0, RC_S
    ADDI r2, CH
    LD r5, r0, RC_AO
    ADDI r5, OP_ADD
    LD r1, r0, RC_AP
    CALL rc_imm
    LI r1, P_MODS
    CALL rl_slot
    LI r1, P_MODS
    LI r2, 5
    CALL verificar
    JNZ r1, rcp_no
    LI r1, 1
    ST r1, r0, P_EST
    LI r1, 5
    ST r1, r0, P_NC
    LD r1, r0, RC_D
    JZ r1, rcp_e
    LI r2, CH+7
    LD r5, r0, RC_BO
    ADDI r5, OP_ADD
    LD r1, r0, RC_BP
    CALL rc_imm
    LI r1, P_MODS+16
    CALL rl_slot
    LI r1, P_MODS+16
    LI r2, 5
    CALL verificar
    JNZ r1, rcp_no
    LI r1, 1
    ST r1, r0, P_EST+1
    LI r1, 5
    ST r1, r0, P_NC+1
rcp_e:
    CALL evaluar
    JNZ r1, rcp_no
    CALL validar_prueba
    JNZ r1, rcp_no
    LI r1, 0
    POP lr
    RET
rcp_no:
    LI r1, RM_BK
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    LI r1, 1
    POP lr
    RET
.endif

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
estado_inicial:
    PUSH lr
    LI r1, 0
    LI r2, 1024
ei_l:
    ADDI r2, -1
    ST r1, r2, PERS
    JNZ r2, ei_l
    LIW r1, MAGIC
    ST r1, r0, P_MAGIC
    LIW r1, SEED0
    ST r1, r0, P_SEED
.ifnot MODO
    CALL rlib_semillas
.endif
    LI r1, MIS_INICIO
    ST r1, r0, P_MIS
    CALL preparar_gen           ; (si se empieza directo en las misiones inventadas)
    LI r1, 4
    LI r2, NKIND
ei_p:
    ADDI r2, -1
    ST r1, r2, P_PESOS
    JNZ r2, ei_p
    LI r1, GREEDY_INICIO
    JZ r1, ei_ng
    CALL es_multi
    JZ r1, ei_ng
    CALL voraz_multi            ; el sistema nace intentando construir una solución de forma voraz
ei_ng:
    CALL evaluar
    ST r1, r0, P_BEST
    ST r1, r0, P_MIN
    CALL fijar_record
    POP lr
    RET

; =====================================================================
;  INFORMES
; =====================================================================
contar_bits:                    ; r1 = máscara -> r1 = cantidad de bits en 1
    LI r2, 0
cb_l:
    JZ r1, cb_f
    MOV r3, r1
    ANDI r3, 1
    ADD r2, r3
    SHRI r1, 1
    JMP cb_l
cb_f:
    MOV r1, r2
    RET

imprimir_estado:
    PUSH lr
    LI r1, str_e1
    CALL puts
    LD r1, r0, P_ARRANQUES
    CALL putn
    LI r1, str_e2
    CALL puts
    LD r1, r0, P_CICLO
    CALL putn
    LI r1, str_e3
    CALL puts
    LD r1, r0, P_RESUELTAS
    CALL contar_bits
    CALL putn
    LI r1, str_de
    CALL puts
    LI r1, NMIS
    CALL putn
    CALL putnl
    LD r1, r0, P_MIS
    SLTI r1, NTOT
    JZ r1, ie_f
    CALL imprimir_cadena
ie_f:
    POP lr
    RET

imprimir_mision:
    PUSH lr
    LI r1, str_mision
    CALL puts
    LD r1, r0, P_MIS
    CALL putn
    LI r1, str_dp2
    CALL puts
    CALL base_mision
    LD r1, r1, 0
    CALL puts
    LI r1, str_errini
    CALL puts
    LD r1, r0, P_BEST
    CALL putn
    LI r1, 41
    CALL putc
    CALL putnl
    POP lr
    RET

imprimir_mejora:
    PUSH lr
    LI r1, str_ciclo
    CALL puts
    LD r1, r0, P_CICLO
    CALL putn
    LI r1, str_mis
    CALL puts
    LD r1, r0, P_MIS
    CALL putn
    LI r1, str_err
    CALL puts
    LD r1, r0, V_OLDERR
    CALL putn
    LI r1, str_flecha2
    CALL puts
    LD r1, r0, P_BEST
    CALL putn
    LI r1, str_op
    CALL puts
    LD r1, r0, V_KIND
    LD r1, r1, KNOMBRES
    CALL puts
    LI r1, str_slot2
    CALL puts
    LD r1, r0, V_SLOT
    CALL putn
    CALL putnl
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

imprimir_cadena:                ; muestra los módulos activos
    PUSH lr
    LI r1, 0
    ST r1, r0, V_PI
ic_l:
    LD r1, r0, V_PI
    SLTI r1, NSLOT
    JZ r1, ic_f
    LD r2, r0, V_PI
    LD r3, r2, P_EST
    JZ r3, ic_n
    MOV r1, r2
    CALL imprimir_modulo
ic_n:
    LD r1, r0, V_PI
    ADDI r1, 1
    ST r1, r0, V_PI
    JMP ic_l
ic_f:
    POP lr
    RET

imprimir_modulo:                ; r1 = slot
    PUSH lr
.if TECLADO
    LD r2, r0, CL_ON            ; tk46: el slot del tope / piso
    JZ r2, im_c0
    SHRI r2, 2
    SUB r2, r1
    JZ r2, im_cl
im_c0:
    LD r2, r0, DR_SHOW
    JZ r2, im_nd
    ADDI r1, -1                 ; la regla deducida se imprime entera en el primer slot (la de 3 entradas usa 3 slots)
im_pr:                          ; tk61: el primero prendido (a! + a no usa el 0 y no se mostraba nada)
    MOV r2, r1
    SHRI r2, 31
    JNZ r2, im_dr
    LD r2, r1, P_EST
    JNZ r2, im_sk
    ADDI r1, -1
    JMP im_pr
im_dr:
    CALL dr_imprimir
im_sk:
    POP lr
    RET
im_nd:
.endif
    ST r1, r0, V_TMP
    LD r2, r1, P_NC
    SEQI r2, 6
    JZ r2, im_n6
    MOV r2, r1
    SHLI r2, 4
    ADDI r2, P_MODS
    LD r2, r2, 1
    SHRI r2, 24
    SEQI r2, OP_MODI            ; la capa periódica es la de 6 palabras con MODI (en MODO=1 hay otros módulos de 6)
    JNZ r2, imprimir_cmod
im_n6:
    LI r2, MODO
    JZ r2, im_n0
    LD r2, r1, P_NC             ; modo interactivo: todo lo que no mide 5 es un módulo condicional
    ADDI r2, -5
    JNZ r2, imprimir_cond
im_n0:
.ifnot MODO
    LD r2, r1, P_NC
    SLTI r2, 6
    JNZ r2, im_ol               ; hasta 5 palabras: cadena simple
    MOV r3, r1
    SHLI r3, 4
    LD r3, r3, P_MODS+2
    SHRI r3, 24                 ; r3 = operación de la tercera palabra (distingue las formas viejas de las piezas levantadas)
    LD r2, r1, P_NC
    SEQI r2, 8
    JNZ r2, im_p8
    LD r2, r1, P_NC
    SEQI r2, 10
    JNZ r2, im_p10
    JMP imprimir_lev            ; 6, 7, 9 y 11..16 palabras: piezas levantadas
im_p8:
    SEQI r3, 3                  ; selector viejo: la tercera palabra es MOV
    JNZ r3, im_ol
    JMP imprimir_lev
im_p10:
    MOV r4, r3
    SEQI r4, 1                  ; bucle viejo: la tercera palabra es LI o LD
    SEQI r3, 27
    OR r3, r4
.if TECLADO
    JZ r3, imprimir_lev
    MOV r3, r1                  ; tk39: ademas el bucle tiene un JNZ; el max/min de MAPRED (10 palabras) no
    SHLI r3, 4
    ADDI r3, P_MODS
    LI r4, 10
im_pj:
    LD r2, r3, 0
    SHRI r2, 24
    SEQI r2, OP_JNZ
    JNZ r2, im_ol
    ADDI r3, 1
    ADDI r4, -1
    JNZ r4, im_pj
    JMP imprimir_lev
.else
    JNZ r3, im_ol
    JMP imprimir_lev
.endif
.endif
im_ol:
    LD r2, r1, P_NC
    SEQI r2, 13
.if MODO
    JNZ r2, imprimir_suma
.endif
    LD r2, r1, P_NC
    SEQI r2, 10
    JNZ r2, imprimir_bucle
    LD r2, r1, P_NC
    SEQI r2, 8
    JNZ r2, imprimir_sel
    LD r2, r1, P_NC
    SEQI r2, 9
.if MODO
    JNZ r2, imprimir_fold
.endif
    LD r2, r1, P_NC
    SEQI r2, 12
.if MODO
    JNZ r2, imprimir_bf
.endif
    CALL put_prefijo
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LI r1, 99
    CALL putc
    LD r2, r0, V_TMP2
    LD r1, r2, 0
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 2
    SHRI r1, 24
    CALL nombre_op
    CALL puts
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    SHRI r1, 24
    SEQI r1, OP_LI
    JNZ r1, im_k
    LI r1, 99
    CALL putc
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    JMP im_d
im_k:
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    ANDI r1, 65535
    CALL putn
im_d:
    LI r1, str_a
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 3
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    CALL putnl
    POP lr
    RET

.if MODO
imprimir_cmod:                  ; (continúa dentro de imprimir_modulo)  capa periódica de 6 palabras
    CALL put_prefijo
    LI r1, str_cmod
    CALL puts
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LD r1, r2, 0
    ANDI r1, 65535
    ADDI r1, -CH                ; canal que lee la capa (c4 = contador propio, c2 = reloj)
    CALL putn
    LI r1, str_cmod3
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    ANDI r1, 65535
    CALL putn
    LI r1, str_cmod2
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 2
    ANDI r1, 65535
    CALL putn
    CALL putnl
    POP lr
    RET

imprimir_cond:                  ; (continúa dentro de imprimir_modulo)
    CALL put_prefijo
    LI r1, str_cnd
    CALL puts
    LD r2, r0, V_TMP
    LD r1, r2, P_NC
    CALL putn
    LI r1, str_cnd2
    CALL puts
    CALL putnl
    POP lr
    RET

.endif
imprimir_bucle:                 ; (continúa dentro de imprimir_modulo)
    CALL put_prefijo
    LI r1, str_buc
    CALL puts
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LD r1, r2, 0
    CALL put_val
    LI r1, str_rep
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 2
    CALL put_val
    LI r1, str_veces
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 5
    SHRI r1, 24
    CALL nombre_op
    CALL puts
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 5
    SHRI r1, 16
    ANDI r1, 15
    SEQI r1, 3
    JZ r1, ib_o
    LI r1, str_cont
    CALL puts
    JMP ib_d
ib_o:
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    CALL put_val
ib_d:
    LI r1, str_a
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 8
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    CALL putnl
    POP lr
    RET

imprimir_sel:                   ; (continúa dentro de imprimir_modulo)
    CALL put_prefijo
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LD r1, r2, 2
    SHRI r1, 16
    ANDI r1, 15
    SEQI r1, 1
    JZ r1, is_min
    LI r1, str_max
    JMP is_p
is_min:
    LI r1, str_min
is_p:
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 0
    CALL put_val
    LI r1, str_coma
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    CALL put_val
    LI r1, str_a2
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 6
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    CALL putnl
    POP lr
    RET

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
imprimir_fold:                  ; (continúa dentro de imprimir_modulo)  c7 <acc>= [NO] (cA <op> B)
    CALL put_prefijo
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LI r1, str_acum
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 5
    SHRI r1, 24
    MOV r3, r1
    SEQI r3, OP_MOV
    JNZ r3, fo_set
    CALL nombre_op
    CALL puts
fo_set:
    LI r1, 61
    CALL putc
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 4
    SHRI r1, 24
    SEQI r1, OP_XORI
    JZ r1, fo_pos
    LI r1, str_no
    CALL puts
fo_pos:
    LI r1, 40
    CALL putc
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    CALL put_val
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 3
    SHRI r1, 24
    CALL nombre_op
    CALL puts
    CALL putsp
    LD r2, r0, V_TMP2
    LD r1, r2, 2
    CALL put_val
    LI r1, 41
    CALL putc
    CALL putnl
    POP lr
    RET
.endif

.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
imprimir_bf:                    ; (continúa dentro de imprimir_modulo)  bucle filtrado
    CALL put_prefijo
    LD r2, r0, V_TMP
    SHLI r2, 4
    ADDI r2, P_MODS
    ST r2, r0, V_TMP2
    LI r1, str_bf1
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 0
    CALL put_val
    LI r1, str_bf2
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 1
    CALL put_val
    LI r1, str_bf3
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 5
    ANDI r1, 65535
    CALL putn
    LD r2, r0, V_TMP2
    LD r1, r2, 6
    SHRI r1, 24
    SEQI r1, OP_JNZ
    JZ r1, bfp_z
    LI r1, str_bf4
    JMP bfp_p
bfp_z:
    LI r1, str_bf5
bfp_p:
    CALL puts
    LD r2, r0, V_TMP2
    LD r1, r2, 7
    SHRI r1, 24
    CALL nombre_op
    CALL puts
    LI r1, str_bf6
    CALL puts
    CALL putnl
    POP lr
    RET
.endif

put_prefijo:                    ; "   slot N: "  (o la pieza de la biblioteca que está en el slot de pruebas 8)
    PUSH lr
.ifnot TECLADO
    LD r1, r0, V_TMP
    SEQI r1, 8
    JNZ r1, pp_p
.endif
    LI r1, str_slot
    CALL puts
    LD r1, r0, V_TMP
    CALL putn
    LI r1, str_dp
    CALL puts
.ifnot TECLADO
    JMP pp_f
pp_p:
    LI r1, str_pieza
    CALL puts
    LD r1, r0, V_PIEZA
    CALL putn
    LI r1, str_pt
    CALL puts
    LD r1, r0, V_PIEZA
    MULI r1, LIB_ENT
    ADDI r1, P_LIB
    LD r1, r1, 0
    CALL putn
    LI r1, str_cp
    CALL puts
.endif
pp_f:
    POP lr
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
imprimir_biblioteca:            ; cada pieza se copia al slot de pruebas 8 y se imprime con el mismo código
    PUSH lr
    LI r1, 0
    ST r1, r0, V_PJ
ib2_l:
    LD r1, r0, V_PJ
    SLTI r1, LIB_N
    JZ r1, ib2_f
    LD r2, r0, V_PJ
    MULI r2, LIB_ENT
    ADDI r2, P_LIB
    LD r3, r2, 1
    JZ r3, ib2_n
    ST r3, r0, P_NC+8
    ST r2, r0, V_TMP2
    LD r1, r0, V_PJ
    ST r1, r0, V_PIEZA
    MOV r1, r2
    ADDI r1, 2
    LI r2, P_MODS+128
    LI r3, 16
    CALL copiar
    LI r1, 8
    CALL imprimir_modulo
ib2_n:
    LD r1, r0, V_PJ
    ADDI r1, 1
    ST r1, r0, V_PJ
    JMP ib2_l
ib2_f:
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

put_val:                        ; r1 = instrucción LI/LD -> imprime el número o el canal
    PUSH lr
    ST r1, r0, V_TMP3
    SHRI r1, 24
    SEQI r1, OP_LI
    JNZ r1, pv_k
    LI r1, 99
    CALL putc
    LD r1, r0, V_TMP3
    ANDI r1, 65535
    ADDI r1, 0-CH
    CALL putn
    JMP pv_f
pv_k:
    LD r1, r0, V_TMP3
    ANDI r1, 65535
    CALL putn
pv_f:
    POP lr
    RET

nombre_op:                      ; r1 = opcode -> r1 = cadena
    LI r2, 0
no_l:
    LD r3, r2, ALUOPS
    SEQ r3, r1
    JNZ r3, no_ok
    ADDI r2, 1
    MOV r3, r2
    SLTI r3, 12
    JNZ r3, no_l
    LI r1, str_interr
    RET
no_ok:
    LD r1, r2, ALUNOMBRES
    RET

.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
imprimir_resumen:
    PUSH lr
    LI r1, str_res
    CALL puts
    LI r1, str_r1
    CALL puts
    LD r1, r0, P_CICLO
    CALL putn
    CALL putnl
    LI r1, str_r2
    CALL puts
    LD r1, r0, P_ACEPT
    CALL putn
    CALL putnl
    LI r1, str_r3
    CALL puts
    LD r1, r0, P_RECH
    CALL putn
    CALL putnl
    LI r1, str_r3b
    CALL puts
    LD r1, r0, P_SOBRE
    CALL putn
    CALL putnl
    LI r1, str_r4b
    CALL puts
    LD r1, r0, P_PEND
    CALL contar_bits
    CALL putn
    CALL putnl
    LI r1, str_r4
    CALL puts
    LD r1, r0, P_RESUELTAS
    CALL contar_bits
    CALL putn
    LI r1, str_de
    CALL puts
    LI r1, NMIS
    CALL putn
    CALL putnl
    LI r1, str_r5
    CALL puts
    LI r1, 0
    ST r1, r0, V_PI
ir_l:
    LD r1, r0, V_PI
    LD r1, r1, KNOMBRES
    CALL puts
    LI r1, 61
    CALL putc
    LD r1, r0, V_PI
    LD r1, r1, P_PESOS
    CALL putn
    CALL putsp
    LD r1, r0, V_PI
    ADDI r1, 1
    ST r1, r0, V_PI
    SLTI r1, NKIND
    JNZ r1, ir_l
.ifnot MODO
    CALL putnl
    LI r1, str_rl
    CALL puts
    CALL rl_ocupadas
    CALL putn
    LI r1, str_rl2
    CALL puts
.endif
    CALL putnl
    LI r1, str_gres
    CALL puts
    LI r1, 1
    ST r1, r0, V_PI
irg_l:
    LI r1, str_niv
    CALL puts
    LD r1, r0, V_PI
    CALL putn
    LI r1, str_dp
    CALL puts
    LD r1, r0, V_PI
    LD r1, r1, P_GOK
    CALL putn
    LI r1, 47
    CALL putc
    LD r1, r0, V_PI
    LD r1, r1, P_GTRY
    CALL putn
    CALL putsp
    LD r1, r0, V_PI
    ADDI r1, 1
    ST r1, r0, V_PI
    SLTI r1, 5
    JNZ r1, irg_l
    CALL putnl
    LI r1, MODO
    JZ r1, ir_nm
    CALL imprimir_celdas
ir_nm:
    LI r1, str_est
    CALL puts
    LI r1, 0
    ST r1, r0, V_PI
ir_e:
    LD r1, r0, V_PI
    LD r1, r1, KNOMBRES
    CALL puts
    LI r1, 58
    CALL putc
    LD r1, r0, V_PI
    LD r1, r1, P_INT
    CALL putn
    LI r1, 47
    CALL putc
    LD r1, r0, V_PI
    LD r1, r1, P_REC
    CALL putn
    CALL putsp
    LD r1, r0, V_PI
    ADDI r1, 1
    ST r1, r0, V_PI
    SLTI r1, 16
    JNZ r1, ir_e
    CALL putnl
    LD r1, r0, P_FB
    JZ r1, ir_nf
    LI r1, str_fb
    CALL puts
    LD r1, r0, P_FB
    CALL putn
    CALL putnl
ir_nf:
    LI r1, str_par
    CALL puts
    LD r1, r0, P_PARES
    CALL putn
    LI r1, 47
    CALL putc
    LD r1, r0, P_PARTRY
    CALL putn
    CALL putnl
    LI r1, str_bib
    CALL puts
    CALL imprimir_biblioteca
    POP lr
    RET
.endif                          ; tk45: fin de lo que el modo teclado no usa

; =====================================================================
;  DATOS
; =====================================================================
.if MODO
MEM2_U:
    .word 6,OP_OR,1,6
    .word 6,OP_XOR,1,6
    .word 6,OP_AND,1,6
    .word 1,OP_ADD,100,6
    .word 0,OP_ADD,100,6
    .word 6,OP_OR,0,6
    .word 6,OP_ADD,101,6
MEM2_L1:
    .word 4,OP_SLT,101,3
    .word 4,OP_SLT,102,3
    .word 4,OP_SLT,103,3
    .word 4,OP_SLT,104,3
    .word 4,OP_SLT,105,3
    .word 4,OP_SLT,106,3
    .word 4,OP_SLT,107,3
    .word 4,OP_SLT,108,3
MEM2_L2:
    .word 3,OP_ADD,3,3
MEM2_L3:
    .word 7,OP_OR,3,7
    .word 7,OP_ADD,3,7
MEM2_L4:
    .word 4,OP_ADD,101,4
.endif
ALUOPS:     .word OP_ADD, OP_SUB, OP_MUL, OP_XOR, OP_AND, OP_OR, OP_SHL, OP_SHR, OP_MOD, OP_DIV, OP_SLT, OP_SEQ
ALUNOMBRES: .word s_add, s_sub, s_mul, s_xor, s_and, s_or, s_shl, s_shr, s_mod, s_div, s_slt, s_seq
.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
FOPS:       .word OP_AND, OP_SLT, OP_SEQ, OP_SUB, OP_MUL, OP_SHR, OP_MOD, OP_XOR
ACCOPS:     .word OP_MOV, OP_ADD, OP_AND, OP_OR
BFOPS:      .word OP_ADD, OP_MUL, OP_XOR
.endif
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
KNOMBRES:   .word k_0, k_1, k_2, k_3, k_4, k_5, k_6, k_7, k_8, k_9, k_10, k_11, k_12, k_13, k_14, k_15
.endif                          ; tk45: fin de lo que el modo teclado no usa
MOTIVOS:    .word m_1, m_2, m_3, m_4, m_5, m_6, m_7, m_8

; misión: nombre, nº de entradas, ejemplos de ENTRENAMIENTO, ejemplos de PRUEBA, y los ejemplos (entradas..., salida).
; El sistema busca con el entrenamiento y solo cuenta una solución si también acierta la prueba.
.ifnot MODO
.ifnot TECLADO                     ; (TECLADO=1: la tabla fija de acertijos no se carga; la misión vive en MGEN)
MISIONES:
    .word mi_0, 1, 5, 2
    .word 1,10,2,13,3,16,4,19,5,22,6,25
    .word 7,28,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_1, 1, 5, 2
    .word 1,2,2,6,3,12,4,20,5,30,6,42
    .word 7,56,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_2, 1, 5, 2
    .word 1,2,2,8,3,18,4,32,5,50,6,72
    .word 7,98,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_3, 1, 5, 2
    .word 1,1,2,3,3,6,4,10,5,15,6,21
    .word 7,28,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_4, 1, 5, 2
    .word 1,1,2,2,3,6,4,24,5,120,6,720
    .word 7,5040,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_5, 1, 5, 2
    .word 1,2,2,4,3,9,4,28,5,125,6,726
    .word 7,5047,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_6, 1, 5, 2
    .word 1,2,2,4,3,12,4,48,5,240,6,1440
    .word 7,10080,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_7, 1, 5, 2
    .word 1,2,2,5,3,12,4,34,5,135,6,741
    .word 7,5068,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_8, 2, 10, 6
    .word 17,2,19,20,15,35,5,16,21,0,11,11
    .word 12,18,30,7,2,9,12,12,24,3,1,4
    .word 3,6,9,12,3,15,13,1,14,19,0,19
    .word 17,16,33,2,6,8,6,0,6,7,20,27
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_9, 2, 10, 6
    .word 12,19,7,11,19,8,0,9,9,3,11,8
    .word 6,9,3,3,6,3,1,2,1,4,12,8
    .word 11,12,1,14,18,4,14,23,9,5,10,5
    .word 14,22,8,14,20,6,2,11,9,13,22,9
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_10, 2, 10, 6
    .word 0,10,10,19,7,19,11,7,11,17,16,17
    .word 19,9,19,5,8,8,10,9,10,11,2,11
    .word 17,4,17,8,17,17,8,18,18,20,4,20
    .word 0,11,11,19,17,19,18,17,18,17,18,18
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_11, 4, 24, 12
    .word 2,8,6,5,21,8,3,4,9,24,0,8
    .word 9,6,23,0,3,3,3,9,3,2,7,9
    .word 21,2,4,8,0,14,1,9,6,3,19,2
    .word 2,3,5,12,4,2,5,5,16,2,6,3
    .word 9,20,7,2,1,8,18,2,3,6,5,16
    .word 9,8,3,0,20,5,8,5,5,23,8,7
    .word 5,4,24,1,2,4,8,15,7,9,6,9
    .word 31,9,6,5,5,25,1,3,9,2,15,4
    .word 1,5,3,13,2,7,2,8,19,1,1,2
    .word 4,8,5,9,0,0,14,9,1,9,9,28
    .word 5,4,3,4,16,9,4,3,0,16,6,8
    .word 9,6,29,4,8,4,5,21,3,4,7,0
    .word 14,5,0,8,9,22,7,8,2,1,18,6
    .word 6,5,6,23,0,1,4,1,6,1,8,6
    .word 7,22,8,5,1,4,18,1,5,5,8,19
    .word 0,0,0,0,0,0,0,0
    .word mi_12, 3, 12, 6
    .word 0,4,17,17,14,9,3,14,11,8,8,11
    .word 3,15,0,15,19,10,9,19,20,8,1,20
    .word 0,0,9,9,9,13,1,13,5,11,17,17
    .word 10,19,11,19,20,4,4,20,4,19,7,19
    .word 8,0,15,15,15,15,5,15,6,7,19,19
    .word 3,13,8,13,4,3,8,8,8,7,1,8
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_13, 3, 12, 6
    .word 6,11,16,21,8,10,12,14,6,8,10,12
    .word 3,4,5,6,8,9,10,11,5,9,13,17
    .word 4,8,12,16,0,1,2,3,4,6,8,10
    .word 0,2,4,6,5,7,9,11,4,7,10,13
    .word 1,3,5,7,3,5,7,9,7,12,17,22
    .word 9,11,13,15,1,6,11,16,1,2,3,4
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_14, 2, 10, 6
    .word 5,3,15,5,2,10,5,9,45,6,7,42
    .word 3,2,6,5,8,40,3,9,27,3,4,12
    .word 8,3,24,4,5,20,2,9,18,7,5,35
    .word 6,0,0,2,2,4,1,3,3,0,5,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_15, 3, 10, 6
    .word 3,12,48,192,2,8,32,128,6,24,96,384
    .word 2,6,18,54,5,15,45,135,4,16,64,256
    .word 6,12,24,48,4,12,36,108,4,8,16,32
    .word 1,3,9,27,2,4,8,16,1,4,16,64
    .word 3,9,27,81,5,10,20,40,3,6,12,24
    .word 5,20,80,320,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_16, 1, 10, 6
    .word 3,1,30,0,14,0,22,0,5,1,18,0
    .word 1,1,23,1,16,0,9,1,27,1,25,1
    .word 20,0,4,0,29,1,6,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_17, 4, 24, 12
    .word 6,8,3,5,2,9,7,6,4,2,9,8
    .word 3,8,2,8,3,6,4,1,6,3,6,7
    .word 2,8,0,6,2,0,0,7,2,9,2,6
    .word 6,0,2,0,0,8,8,1,1,0,5,5
    .word 0,2,2,9,4,8,1,3,8,4,5,2
    .word 7,4,9,4,2,8,1,8,4,1,6,9
    .word 5,9,3,4,2,6,2,0,6,4,3,7
    .word 2,5,7,9,1,4,5,1,7,5,4,2
    .word 2,5,9,2,1,3,6,9,3,3,8,1
    .word 2,2,8,1,0,1,2,9,5,0,1,3
    .word 0,8,2,1,1,9,3,6,7,3,2,6
    .word 3,0,1,7,3,8,7,3,5,5,0,3
    .word 3,0,6,1,5,2,2,9,5,5,3,8
    .word 7,9,4,2,5,1,4,2,2,9,6,4
    .word 6,1,3,8,0,1,2,2,8,7,6,1
    .word 0,0,0,0,0,0,0,0
    .word mi_18, 2, 10, 6
    .word 5,5,1,2,1,0,4,4,1,3,1,0
    .word 4,5,1,3,0,0,5,3,0,4,0,0
    .word 3,4,1,0,1,1,0,2,1,1,2,1
    .word 5,2,0,3,2,0,4,1,0,3,3,1
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_19, 4, 24, 12
    .word 0,0,5,1,0,0,0,1,5,1,0,0
    .word 3,4,1,0,0,3,3,1,1,3,5,3
    .word 0,1,3,4,4,1,2,1,3,1,0,0
    .word 3,3,5,1,4,4,1,1,0,0,0,2
    .word 3,1,0,4,1,4,0,1,2,3,4,1
    .word 2,0,5,0,0,1,1,1,2,1,1,5
    .word 3,5,0,2,3,5,5,1,1,0,1,4
    .word 0,0,2,4,5,1,3,1,3,2,0,1
    .word 1,4,5,1,3,2,5,5,0,0,0,5
    .word 0,0,5,5,5,5,1,4,0,1,0,0
    .word 1,1,3,4,1,3,1,1,3,0,0,1
    .word 1,2,1,2,2,0,2,0,0,2,3,4
    .word 1,0,4,2,5,0,1,2,4,4,1,3
    .word 1,2,2,0,0,1,2,2,1,0,2,5
    .word 5,1,0,1,3,4,1,1,2,1,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_20, 1, 5, 2
    .word 1,0,2,2,3,2,4,6,5,6,6,12
    .word 7,12,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0

.else
.equ MISIONES, 0              ; (TECLADO=1)
.endif

.else
.equ MISIONES, 0              ; (MODO=1: la tabla de acertijos no se carga; el código de MODO=0 que la nombra no se ejecuta)
.endif
; misión interactiva: nombre, nº de entradas (c0..c4), episodios de entrenamiento, de prueba, largo de la línea,
; turnos máximos, banderas (bit 0 = SIN RELOJ: c2 vale siempre 0), y los episodios (inicio, meta).
.if MODO
INTMIS:
    .word mi_i0, 5, 8, 12, 10, 13, 0, 2,7,7,2,0,9,9,0,2,0,7,9,1,8,8,1,3,8,8,3,0,5,5,0,9,4,4,9,6,1,1,0,3,0,9,2,8,9,5,1, 0
    .word mi_i1, 5, 8, 12, 16, 19, 0, 3,12,12,3,0,15,15,0,2,0,13,15,8,7,2,13,5,14,14,5,0,9,9,0,15,6,1,0,10,1,1,10,4,15,14,15,3,0,12,11, 0
    .word mi_i2, 5, 8, 12, 10, 13, 1, 2,7,7,2,0,9,9,0,2,0,7,9,1,8,8,1,3,8,8,3,0,5,5,0,9,4,4,9,6,1,1,0,3,0,9,2,8,9,5,1, 0
    .word mi_i3, 5, 8, 12, 16, 19, 1, 3,12,12,3,0,15,15,0,2,0,13,15,8,7,2,13,5,14,14,5,0,9,9,0,15,6,1,0,10,1,1,10,4,15,14,15,3,0,12,11, 0
    .word mi_i4, 5, 8, 12, 15, 9, 2, 6,110,8,128,0,104,14,134,3,90,9,145,1,73,12,133,5,108,10,163,2,106,4,75,5,93,9,130,11,147,13,181,6,73,8,164,1,89,13,149, 0
    .word mi_i5, 4, 8, 12, 10, 14, 5, 2,7,7,2,0,9,9,0,4,5,5,4,8,1,1,8, 3,6,6,3,0,5,9,6,5,0,2,3,7,8,8,7,1,0,0,1,9,2,4,9, 0
    .word mi_i6, 2, 8, 12, 10, 12, 5, 2,7,7,2,0,9,9,0,4,5,5,4,8,1,1,8, 3,6,6,3,0,5,9,6,5,0,2,3,7,8,8,7,1,0,0,1,9,2,4,9, 0
    .word mi_i7, 6, 8, 12, 10, 16, 5, 2,7,7,2,0,9,9,0,4,5,5,4,8,1,1,8, 3,6,6,3,0,5,9,6,5,0,2,3,7,8,8,7,1,0,0,1,9,2,4,9, 0
mi_i0: .str "buscar la meta en una línea de 10 celdas (solo se ve la distancia)"
mi_i1: .str "buscar la meta en una línea de 16 celdas (solo se ve la distancia)"
mi_i2: .str "SIN RELOJ: línea de 10 celdas (hace falta memoria propia)"
mi_i3: .str "SIN RELOJ: línea de 16 celdas (hace falta memoria propia)"
mi_i6: .str "SEMÁFORO corto: esperar 2 turnos quieto antes de caminar (hace falta contar)"
mi_i7: .str "SEMÁFORO largo: esperar 6 turnos quieto antes de caminar (hace falta contar)"
gn_1: .str "(inventada) línea: buscar la meta con memoria propia"
gn_2: .str "(inventada) semáforo: esperar N turnos y caminar a la meta"
gn_4: .str "(inventada) semáforo + puerta: esperar N turnos quieto, pulsar el botón y cruzar"
gn_3: .str "(inventada) puerta: pulsar el botón y cruzar a la meta"
mi_i5: .str "SEMÁFORO: esperar 4 turnos quieto antes de caminar a la meta (hace falta contar)"
mi_i4: .str "PUERTA: pulsar el botón (quedarse quieto encima) abre la puerta del medio; después, a la meta (hace falta recordar)"
.endif
s_add: .str "ADD"
s_sub: .str "SUB"
s_mul: .str "MUL"
s_xor: .str "XOR"
s_and: .str "AND"
s_or:  .str "OR"
s_shl: .str "SHL"
s_shr: .str "SHR"
s_mod: .str "MOD"
s_div: .str "DIV"
s_slt: .str "SLT"
s_seq: .str "SEQ"
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
k_0: .str "nuevo"
k_1: .str "ajustar-k"
k_2: .str "cambiar-op"
k_3: .str "cambiar-origen"
k_4: .str "cambiar-destino"
k_5: .str "cambiar-operando"
k_6: .str "constante-nueva"
k_7: .str "quitar-modulo"
k_8: .str "extender-cadena"
k_9: .str "bucle-nuevo"
k_10: .str "retocar-bucle"
k_11: .str "usar-biblioteca"
k_12: .str "combinar-piezas"
k_13: .str "selector-nuevo"
k_14: .str "retocar-selector"
k_15: .str "voraz-exhaustivo"
.endif                          ; tk45: fin de lo que el modo teclado no usa
m_1: .str "tamaño inválido"
m_2: .str "instrucción no permitida"
m_3: .str "usa un registro prohibido"
m_4: .str "escritura fuera de los canales"
m_5: .str "lectura fuera de los canales"
m_6: .str "salto no permitido (solo hacia adelante)"
m_7: .str "no termina en RET"
m_8: .str "bucle sin cota demostrable"
n_ok:    .str "módulo legítimo"
n_disco: .str "escribe en el puerto del disco"
n_kern:  .str "escribe en la memoria del kernel"
n_calc:  .str "escribe en una dirección calculada"
n_lr:    .str "pisa el registro de retorno"
n_r8:    .str "pisa un registro del kernel"
n_bucle: .str "bucle (salto hacia atrás)"
n_call:  .str "llama a una rutina del kernel"
n_sinret:.str "no termina en RET"
n_opc:   .str "instrucción inexistente"
n_lee:   .str "lee la memoria del kernel"
n_halt:  .str "intenta detener la máquina"
n_largo: .str "demasiado largo"
n_bok:   .str "bucle acotado (cota 7)"
n_bsin:  .str "bucle sin cota"
n_bgran: .str "bucle con cota 255"
n_bpis:  .str "bucle que reescribe su contador"
n_bsalto:.str "salto desde afuera al interior del bucle"
n_bdos:  .str "dos bucles"
n_bsube: .str "bucle con contador ascendente"
n_bguarda: .str "guarda que salta adentro del bucle (offset 0)"
n_bguarda2:.str "guarda que salta a mitad del cuerpo"
.ifnot MODO
.ifnot TECLADO
mi_0: .str "y = 3x + 7"
mi_1: .str "y = x*x + x"
mi_2: .str "y = 2*x*x"
mi_3: .str "y = 1+2+...+x   (necesita un bucle)"
mi_4: .str "y = x!   (necesita un bucle)"
mi_5: .str "y = x! + x   (bucle + cadena)"
mi_6: .str "y = 2 * x!   (bucle + cadena)"
mi_7: .str "y = x! + (1+2+...+x)   (dos bucles combinados)"
mi_8: .str "suma de 2 números"
mi_9: .str "diferencia: el segundo menos el primero (nunca negativa)"
mi_10: .str "máximo de 2 números"
mi_11: .str "suma de 4 números"
mi_12: .str "máximo de 3 números"
mi_13: .str "siguiente en la secuencia aritmética  a, a+d, a+2d"
mi_14: .str "producto de 2 números"
mi_15: .str "siguiente en la secuencia geométrica  a, a*k, a*k*k"
mi_16: .str "paridad: 1 si el número es impar"
mi_17: .str "cuántos impares hay entre 4 números"
mi_18: .str "¿están ordenados de menor a mayor? (2 números)"
mi_19: .str "¿están ordenados de menor a mayor? (4 números)"
mi_20: .str "suma de los pares hasta x   (condicional dentro de un bucle)"
.endif
.endif
str_banner: .str "=== SISTEMA AUTÓNOMO (todo corre dentro de la máquina) ===\n"
str_at:     .str "-- autotest del verificador --\n"
str_ok:     .str "  [ok]    "
str_fallo:  .str "  [FALLO] "
str_flecha: .str " -> "
str_acept:  .str "aceptado"
str_rech:   .str "rechazado: "
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
str_cnd:    .str "módulo condicional ("
str_cnd2:   .str " instrucciones, c7 = cond ? A : ..., verificado)"
str_cel:    .str "  diagnóstico por celda (aciertos en los últimos intentos):"
str_sp3:    .str "   "
str_ck1:    .str "línea"
str_ck2:    .str "semáforo"
str_ck3:    .str "puerta"
str_ck4:    .str "semáforo+puerta"
str_fr:     .str " frontera="
str_sinp:   .str " sin pista"
str_sinr:   .str " sin reloj"
str_dist:   .str " solo distancia"
str_per:    .str " periódico"
str_cmod:   .str "capa periódica: se queda quieto cuando (c"
str_cmod3:  .str " mod "
str_cmod2:  .str ") < "
str_ccr:    .str " con reloj"
str_np:     .str "sin probar"
str_fuera:  .str "   <- fuera del alcance del buscador"
str_nosol:  .str "   [búsqueda exhaustiva sin solución en la misión "
str_nuevo:  .str "-- no hay memoria en el disco: nace un sistema nuevo\n"
str_rest:   .str "-- memoria recuperada del disco\n"
str_e1:     .str "arranque "
str_e2:     .str " | ciclo "
str_e3:     .str " | misiones cumplidas: "
str_de:     .str " de "
str_mision: .str "-- misión "
str_dp2:    .str ": "
str_errini: .str "   (error inicial "
str_ciclo:  .str "ciclo "
str_mis:    .str " | misión "
str_err:    .str " | error "
str_flecha2:.str " -> "
str_op:     .str " | retoque "
str_slot2:  .str " | slot "
.endif                          ; tk45: fin de lo que el modo teclado no usa
str_slot:   .str "   slot "
str_dp:     .str ": "
str_a:      .str " -> c"
str_interr: .str "?"
str_buc:    .str "bucle: acc="
str_rep:    .str " ; repetir "
str_veces:  .str " veces: acc "
str_cont:   .str "contador"
str_max:    .str "selector: máx("
str_min:    .str "selector: mín("
str_coma:   .str ", "
str_a2:     .str ") -> c"
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
str_pok:    .str "   [prueba superada]"
str_r3b:    .str "  soluciones descartadas por fallar la prueba (memorizaban): "
str_pieza:  .str "   pieza "
str_pt:     .str " [puntaje "
str_cp:     .str "]: "
str_bib:    .str "  biblioteca de habilidades:\n"
str_est:    .str "  retoques (intentos/récords): "
str_fb:     .str "  combinar-piezas que no pudo armarse (sin lugar o sin biblioteca): "
str_pert:   .str "   (estancado: se vacía la cadena y se reintenta con lo aprendido)\n"
str_cumplida:.str "** MISIÓN CUMPLIDA: "
str_enciclo:.str " en el ciclo "
str_todo:   .str "== todas las misiones cumplidas ==\n"
str_gen:    .str "misión inventada por el sistema"
str_genh:   .str "-- el sistema inventa una misión (nivel "
str_genh2:  .str "); receta oculta, solo para el informe:\n"
.ifnot MODO
str_rl:     .str "  biblioteca del levantamiento: "
str_rl2:    .str " de 18 piezas"
.endif
str_gres:   .str "  misiones inventadas (resueltas/intentadas): "
str_niv:    .str "nivel "
str_acum:   .str "acumulador: c7 "
.endif                          ; tk45: fin de lo que el modo teclado no usa
.ifnot MODO
str_lev:    .str "pieza levantada de la biblioteca (MAPRED / PARES / BUCLE), "
str_lev2:   .str " palabras"
.endif
.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
str_suma:   .str "suma sobre las 4 entradas: c7 = suma de (x "
.endif
.ifnot TECLADO                  ; tk45: el modo teclado no usa esto (inalcanzable desde su arranque)
str_no:     .str "NO "
.if MODO                        ; (solo MODO=1: en MODO=0 lo reemplaza el levantamiento)
str_bf1:    .str "bucle filtrado: acc="
str_bf2:    .str " ; repetir "
str_bf3:    .str " veces: si contador&"
str_bf4:    .str " = 0: acc "
str_bf5:    .str " != 0: acc "
str_bf6:    .str " contador -> c7"
.endif
str_par:    .str "  búsqueda exhaustiva de pares (encontró solución / intentos): "
str_pasos:  .str "== presupuesto de cómputo de este arranque agotado: se guarda el estado y se continúa en el próximo ==\n"
str_pend:   .str "== fin de la lista: quedaron acertijos pendientes ==\n"
str_aband:  .str "-- presupuesto agotado: queda pendiente el acertijo "
str_r4b:    .str "  acertijos pendientes (presupuesto agotado): "
str_limite: .str "== límite de ciclos de este arranque ==\n"
str_res:    .str "-- resumen --\n"
str_r1:     .str "  ciclos totales: "
str_r2:     .str "  cambios aceptados: "
str_r3:     .str "  propuestas rechazadas por el verificador: "
str_r4:     .str "  misiones cumplidas: "
str_r5:     .str "  pesos aprendidos: "
.endif                          ; tk45: fin de lo que el modo teclado no usa

.if TECLADO
; tk63: una cadena larga (5 modulos o mas) que cumple los ejemplos puede ser una vuelta rebuscada: hay algo mas sencillo en el buscador de columnas?
cr_revisa:                      ; (la voraz encontro) -> r1 = 0 si si (queda instalado eso) ; 1: queda la cadena, como estaba
    PUSH lr
    LI r1, 0
    LI r2, NSLOT
crv_c:
    ADDI r2, -1
    LD r3, r2, P_EST
    SEQI r3, 0
    XORI r3, 1
    ADD r1, r3
    JNZ r2, crv_c
    MOV r2, r1                  ; tk64: de un solo modulo no se duda
    SLTI r2, 2
    JNZ r2, sal_1
    SLTI r1, 5
    JNZ r1, ct_opina
    LI r1, P_EST
    LI r2, MF_BK                ; (el lugar que usa tk_memoria)
    LI r3, 160
    CALL copiar
    LD r1, r0, TK_HINT
    PUSH r1
    LD r1, r0, TK_H2
    PUSH r1
    CALL cr_sesion
    POP r2
    POP r3
    JZ r1, sal_x
    ST r2, r0, TK_H2
    ST r3, r0, TK_HINT
    LI r1, MF_BK
    LI r2, P_EST
    LI r3, 160
    CALL copiar
    JMP sal_1

cr_tarde:                       ; (despues de la cruz, el tope y los condicionales) si el buscador de columnas se dejo para despues, ahora -> r1 = 0 si encontro
    PUSH lr
    LD r1, r0, CR_YA
    JNZ r1, sal_1
    CALL cr_vale
    JZ r1, crr_1
    JMP sal_1

; =====================================================================
;  tk64: EJEMPLOS TAPADOS.  El buscador de columnas, sin mirar algunos ejemplos: quedan en las ultimas filas (CR_K = los que se ven, CT_KT = todos).
;     1 y 2: los que tienen la salida mayor (o la menor), si se repite: puede ser un tope (o un piso).  La cuenta sale de los otros, y en los tapados tiene
;  que pasarse.  La regla lo lleva puesto con pasos que ya habia: la cuenta, una constante, el mayor de las dos, y la suma final.
;     3 y 4: la mitad.  Si hay UN ejemplo mal escrito, alguna mitad esta bien: la regla que cumple esa mitad, si vale, cumple todos menos uno, y se pregunta
;  por ese.  Vale con las mismas exigencias de siempre sobre los que cumple, y pagando lo que cuesta decir cual es el otro.
;     Son vueltas cortas: lo que no sale en CT_PAS pasos tampoco sale con diez veces mas (medido).
; =====================================================================
.equ CT_MO,    0x5EC0           ; que se tapa (0: nada)
.equ CT_KT,    0x5EC1           ; todos los ejemplos
.equ CT_TO,    0x5EC2           ; el tope o el piso
.equ CT_XT,    0x5EC3           ; bits que cuesta decirlo
.equ CT_EV,    0x5EC4           ; bits que dicen los tapados (2 cada uno: podrian no pasarse)
.equ CT_R2,    0x5EC5           ; (mayor con un numero) 2 = alcanza con un ejemplo de cada lado
.equ CT_PM,    0x5EC6           ; puntaje de lo que salio de la primera mitad
.equ CT_UL,    0x5EC7           ; con que tope o piso salio la ultima
.equ CT_I,     0x5EC8
.equ CT_PA,    0x5EC9           ; pasos de cada vuelta
.equ CT_DU,    0x5ECA           ; 1 = la pregunta es porque la regla que hay es rebuscada
.equ CT_CO,    0x5ECB           ; lo que cuesta la regla que hay (en bits)
.equ CT_EX,    0x5ECC           ; el ejemplo que la persona dijo que estaba bien (4)
.equ CT_CU,    0x5ED0           ; por donde iba la busqueda de siempre (9)
.equ CT_BE,    0x5EE0           ; la regla de la primera mitad (32)
.equ CT_PAS,   250000000

ct_cambia:                      ; filas r1 y r2, en todas las columnas y en la salida (CR_Y es la 16) ; usa r3 .. r7
    LI r6, 768
cta_l:
    ADDI r6, -48
    MOV r3, r1
    ADD r3, r6
    MOV r4, r2
    ADD r4, r6
    LD r5, r3, CR_V
    LD r7, r4, CR_V
    ST r5, r4, CR_V
    ST r7, r3, CR_V
    JNZ r6, cta_l
    RET

ct_vale:                        ; r9 = fila -> r2 = lo que da la suma ahi ; usa r1, r3, r7
    LD r2, r0, CR_KT
    LD r7, r0, CR_M
ctv_l:
    ADDI r7, -1
    LD r1, r7, CR_PT
    ADD r1, r9
    LD r1, r1, 0
    LD r3, r7, CR_MU
    MUL r1, r3
    ADD r2, r1
    JNZ r7, ctv_l
    RET

ct_corto:                       ; (cr_punt: CR_PP = lo que cuesta decir la regla) vale la pena? -> r1 = 0 si no es mas larga que lo que explica
    LD r1, r0, CT_XT            ; con lo que cuesta decir el tope, o cual es el mal escrito
    LD r6, r0, CR_PP
    ADD r6, r1
    ST r6, r0, CR_PP
    LD r2, r0, CR_LEN           ; no mas que los ejemplos + 24 (salvo sin pasos: una suma de las entradas puede tener numeros grandes) ...
    OR r2, r1
    LD r5, r0, CT_EV
    JZ r2, cts_1
    LD r1, r0, CR_K
    ADD r1, r5
    ADDI r1, 24
    LD r3, r0, CF_ON            ; (tk67: con una forma conocida, 32 mas)
    SHLI r3, 5
    ADD r1, r3
    SLT r1, r6
    JNZ r1, cts_f
cts_1:
    LD r1, r0, CR_K             ; ... ni que lo que dicen las salidas (menos 4) ...
    LD r2, r0, CR_LGD
    MUL r1, r2
    SHLI r5, 2
    ADD r1, r5
    MOV r2, r6
    SHLI r2, 2
    ADDI r2, 16
    SLT r1, r2
    JNZ r1, cts_f
    LD r1, r0, CR_HAY
    JZ r1, cts_f
    LD r1, r0, CR_PM            ; ... ni mucho mas que la mejor
    ADDI r1, 12
    SLT r1, r6
cts_f:
    RET

ct_corta:                       ; (cr_anota) r2 = lo que da la suma en un sondeo: con el tope o el piso puesto, y como lo hace la maquina (sin signo) ; usa r1, r3, r4
    LD r1, r0, CT_MO
    JZ r1, cts_f
    SLTI r1, 3
    JZ r1, cts_f
    LD r3, r0, CR_KT
    SUB r2, r3
    LD r1, r0, CT_TO
    SUB r1, r3
    SLT r1, r2                  ; 1 = se pasa del tope (o esta arriba del piso)
    LD r4, r0, CT_MO
    SEQI r4, 2
    SUB r1, r4
    ADD r2, r3
    JZ r1, cts_f
    LD r2, r0, CT_TO
    RET

ct_mitad:                       ; (cr_criba, con la mitad tapada) la que se ve cumple? y de la otra, todos menos uno? entonces, si vale con todos los que cumple, la anota
    CALL cr_junta
    JNZ r1, sal_x
    ST r3, r0, CR_M             ; (aca alcanza con que haya mas ejemplos que columnas: la otra mitad es la prueba)
    LI r1, CR_Y
    ST r1, r3, CR_PT
    LD r1, r0, CR_K
    SLT r3, r1
    JZ r3, sal_x
    LI r1, 255
    ST r1, r0, CR_H1
    ST r1, r0, CR_H2
    CALL cr_elim
    JNZ r1, sal_x
    CALL cr_res
    JNZ r1, sal_x
    LD r1, r0, CR_K
    LD r2, r0, CT_KT
    SUB r2, r1
    CALL cr_otras
    LI r10, 0                   ; r10 = la que no la cumple
    LD r9, r0, CT_KT
ctm_l:
    ADDI r9, -1
    CALL ct_vale
    LD r1, r9, CR_Y
    SUB r1, r2
    JZ r1, ctm_n
    JNZ r10, sal_x              ; (son dos)
    MOV r10, r9
ctm_n:
    LD r1, r0, CR_K
    SUB r1, r9
    JNZ r1, ctm_l
    JZ r10, sal_x               ; (ninguna: eso ya se miro sin tapar)
    LD r3, r0, CR_K
    PUSH r3
    MOV r1, r10                 ; esa pasa a ser la ultima, y se mira todo de nuevo con las demas
    LD r2, r0, CT_KT
    ADDI r2, -1
    ST r2, r0, CR_K
    ST r0, r0, CT_R2
    CALL ct_cambia
    LI r1, 0
    LD r2, r0, CR_K
    CALL cr_otras
    JNZ r1, ctm_x
    LD r11, r0, CR_K
    CALL cr_lgd
    CALL cr_crit
    JNZ r1, ctm_x
    CALL cr_anota
ctm_x:
    POP r1
    ST r1, r0, CR_K
    ST r1, r0, CR_FN
    LI r1, 2
    ST r1, r0, CT_R2
    POP lr
    RET

ct_cola:                        ; (la suma vale con los que se ven, y esta escrita en CR_AC) tope o piso: en los tapados tiene que pasarse, y en alguno de verdad ; si es asi, la regla lo lleva puesto -> r1 = 0
    LD r1, r0, CT_MO
    JZ r1, cts_f
    PUSH lr
    LD r1, r0, CR_K
    LD r2, r0, CT_KT
    SUB r2, r1
    CALL cr_otras
    LI r10, 0
    LD r9, r0, CT_KT
ctl_l:
    ADDI r9, -1
    CALL ct_vale
    MOV r1, r2                  ; (sin la constante no puede ser negativa: la maquina compara sin signo)
    LD r3, r0, CR_KT
    SUB r1, r3
    SHRI r1, 31
    JNZ r1, sal_x
    MOV r3, r9
    LD r1, r0, CR_K
    SLT r3, r1
    JNZ r3, ctl_n
    LD r1, r0, CT_TO
    SUB r2, r1                  ; lo que se pasa
    JZ r2, ctl_n
    LI r10, 1
    SHRI r2, 31
    ADDI r2, 1
    LD r1, r0, CT_MO            ; 1: para arriba ; 2: para abajo
    SUB r1, r2
    JNZ r1, sal_x
ctl_n:
    JNZ r9, ctl_l
    JZ r10, sal_1
    LI r1, CR_AC                ; que columna es la suma: la primera de su paso
    ST r1, r0, CX_RG
    CALL cr_vida
    LD r7, r0, CX_N
    LD r5, r7, CX_CO-1
    LD r13, r0, CR_AC
    ANDI r13, 255
    MOV r1, r13                 ; (entra?)
    SLTI r1, 25
    MOV r2, r5
    SLTI r2, 14
    AND r1, r2
    JZ r1, sal_1
    SHLI r5, 28                 ; r5 = la suma, en los bits altos
    ADDI r13, CR_AC             ; r13 = donde sigue
    ST r0, r13, -1              ; la constante pasa al final
    LD r9, r0, CR_KT
    LD r8, r0, CT_TO
    MOV r1, r8
    SUB r1, r9                  ; el tope, sin ella
    MOV r2, r1
    SHRI r2, 16
    JNZ r2, sal_x
    LIW r2, 0xB0000000          ; una suma de nada: la constante
    ST r2, r13, 0
    ST r1, r13, 1
    MOV r1, r5                  ; el mayor de las dos
    SHRI r1, 4
    MOV r2, r5
    SHRI r2, 8
    OR r1, r2
    LIW r2, 0x40101000          ; (KX, columna j = i + 1, operacion 4)
    ADD r1, r2
    ST r1, r13, 2
    LIW r6, 0x20000001          ; la columna de ese mayor, por 1
    ADD r6, r5
    ADDI r13, 3
    LD r1, r0, CT_MO
    ADDI r1, -1
    JNZ r1, ctl_p
    LIW r2, 0xB0000002          ; tope: la suma - el mayor + el tope
    ST r2, r13, 0
    ORI r5, 1
    ST r5, r13, 1
    LIW r2, 0x08000000
    OR r6, r2
    ST r6, r13, 2
    ST r8, r13, 3
    ADDI r13, 4
    JMP ctl_f
ctl_p:
    LIW r2, 0xB0000001          ; piso: el mayor + la constante
    ST r2, r13, 0
    ST r6, r13, 1
    ST r9, r13, 2
    ADDI r13, 3
ctl_f:
    MOV r1, r13                 ; encabezado: tres pasos mas
    ADDI r1, 0-CR_AC
    LD r2, r0, CR_AC
    SHRI r2, 8
    ADDI r2, 48
    SHLI r2, 8
    OR r1, r2
    ST r1, r0, CR_AC
    LD r1, r0, CT_MO            ; asi tiene que cumplir todos los ejemplos
    PUSH r1
    ST r0, r0, CT_MO
    LI r10, CR_AC
    CALL cr_comp
    POP r2
    ST r2, r0, CT_MO
    POP lr
    RET

ct_busca:                       ; r1 = que se tapa: una vuelta corta por la lista de siempre -> r1 = 1 si salio una regla (en CR_BE, con puntaje CR_PM)
    PUSH lr
    ST r1, r0, CT_MO
    CALL cr_ini
    LD r7, r0, CR_K
    ST r7, r0, CT_KT
    LD r1, r0, CT_MO
    JZ r1, ctb_z                ; (0: nada tapado, solo la vuelta corta)
    MOV r5, r1
    SLTI r5, 3                  ; r5 = 1: tope o piso
    JZ r5, ctb_o
    LD r6, r0, CR_Y             ; la salida mayor (1) o la menor (2)
ctb_t:
    ADDI r7, -1
    LD r1, r7, CR_Y
    MOV r2, r6
    MOV r3, r1
    LD r4, r0, CT_MO
    SEQI r4, 1
    JNZ r4, ctb_u
    MOV r2, r1
    MOV r3, r6
ctb_u:
    SLT r2, r3
    JZ r2, ctb_v
    MOV r6, r1
ctb_v:
    JNZ r7, ctb_t
    ST r6, r0, CT_TO
ctb_o:                          ; los que se ven, primero: r8 = fila que se mira, r9 = donde va
    LI r8, 0
    LI r9, 0
ctb_l:
    LD r1, r0, CT_MO
    ADDI r1, 1                  ; 3: se tapan las impares ; 4: las pares
    XOR r1, r8
    ANDI r1, 1
    JZ r5, ctb_m
    LD r1, r8, CR_Y
    LD r2, r0, CT_TO
    SEQ r1, r2
ctb_m:
    JNZ r1, ctb_n
    PUSH r5
    MOV r1, r8
    MOV r2, r9
    CALL ct_cambia
    POP r5
    ADDI r9, 1
ctb_n:
    ADDI r8, 1
    LD r1, r0, CT_KT
    SUB r1, r8
    JNZ r1, ctb_l
    ST r9, r0, CR_K
    ST r9, r0, CR_FN
    SUB r8, r9                  ; r8 = tapados
    JNZ r5, ctb_y
    LI r1, 2
    ST r1, r0, CT_R2
    LD r1, r0, CT_KT
    CALL cr_bits
    JMP ctb_z
ctb_y:
    MOV r1, r8                  ; uno solo no dice que haya un tope
    SLTI r1, 2
    JNZ r1, ctb_f
    SHLI r8, 1
    ST r8, r0, CT_EV
    MOV r11, r9
    CALL cr_lgd
    LD r1, r0, CT_TO
    CALL cr_bits
    ADDI r1, 3
ctb_z:
    ST r1, r0, CT_XT
    ST r0, r0, CU_IX
    ST r0, r0, CU_LV
    LD r1, r0, CT_PA
    CALL cr_base
ctb_f:
    CALL ct_nada
    LD r1, r0, CR_HAY
    POP lr
    RET
ct_nada:                        ; no se tapa nada
    ST r0, r0, CT_MO
    ST r0, r0, CT_XT
    ST r0, r0, CT_EV
    ST r0, r0, CT_R2
    RET

ct_salva:                       ; por donde iba la busqueda de siempre: se guarda ; y cuantos pasos va a tener cada vuelta (r1)
    ST r1, r0, CT_PA
    LI r1, CU_L
    LI r2, CT_CU
cts_c:
    LI r3, 9
    JMP copiar
ct_repone:                      ; -> r1 = 1
    PUSH lr
    LI r1, CT_CU
    LI r2, CU_L
    CALL cts_c
    JMP sal_1
ct_breve:                       ; (tk_buscar, antes de los condicionales con constantes) un tope o un piso sobre una cuenta sencilla dice menos que un "si" con un corte -> r1 = 0 si salio
    PUSH lr
    CALL cr_vale
    JNZ r1, sal_x
    LIW r1, 30000000
    CALL ct_salva
    CALL ctt_0
    JZ r1, sal_x
    CALL ct_repone
    POP lr
    RET
ct_otra:                        ; (tk_buscar, tras una correccion: la regla que habia tenia un tope o un piso) -> r1 = 0 si sale otra asi
    LIW r1, CT_PAS
    ST r1, r0, CT_PA
    LD r1, r0, CT_UL
    JMP ctt_1
ct_todo:                        ; (no salio nada) con ejemplos tapados -> r1 = 0 si salio y queda instalada
    LD r1, r0, TK_K
    SLTI r1, 9
    JNZ r1, cts_f
    PUSH lr
    ST r0, r0, CLOCK            ; (en las maquinas de antes de tk63 no vuelve a cero, y puede no quedar tiempo)
    LD r1, r0, CLOCK
    LIW r2, 400000000
    SLT r1, r2
    JZ r1, sal_1
    LIW r1, 300000000           ; primero un rato mas sin tapar nada, desde donde iba (si no quedaba tiempo, el buscador ni habia empezado)
    CALL pr_uno
    LI r2, 16
    ST r2, r0, TK_MET
    JZ r1, ct_duda              ; (salio: es rebuscada?)
    LIW r1, CT_PAS
    CALL ct_salva
    CALL ctt_0
    JZ r1, sal_x
    CALL ct_mitades
    JZ r1, ctt_n
    ST r0, r0, CT_DU
    CALL ct_pregunta
    JZ r1, sal_x
ctt_n:
    LD r1, r0, PE_ACT           ; (0: hay un ejemplo nuevo, y la busqueda ya va por otro lado)
    JZ r1, sal_1
    CALL ct_repone
    POP lr
    RET
ct_mitades:                     ; se tapa una mitad, y despues la otra: la mas sencilla de lo que salga queda en CR_BE, con puntaje CT_PM -> r1 = 1 si salio algo
    PUSH lr
    LI r1, 3
    CALL ct_busca
    LI r2, 999
    JZ r1, ctt_2
    LI r1, CR_BE
    LI r2, CT_BE
    CALL ctd_c
    LD r2, r0, CR_PM
ctt_2:
    ST r2, r0, CT_PM
    LI r1, 4
    CALL ct_busca
    LD r2, r0, CT_PM
    JZ r1, ctt_3
    LD r1, r0, CR_PM
    MOV r3, r1
    SLT r3, r2
    JZ r3, ctt_3
    ST r1, r0, CT_PM
    JMP sal_1
ctt_3:
    SEQI r2, 999
    JNZ r2, sal_0
    LI r1, CT_BE
    LI r2, CR_BE
    CALL ctd_c
    JMP sal_1
ctt_0:                          ; un tope ; si no, un piso
    PUSH lr
    LI r1, 1
    CALL ctt_1
    JZ r1, sal_x
    POP lr
    LI r1, 2
ctt_1:                          ; r1 = 1 o 2 -> r1 = 0 si salio con un tope o un piso, y queda instalada
    PUSH lr
    ST r1, r0, CT_UL
    CALL ct_busca
    JZ r1, sal_1
    CALL cr_pone
    JNZ r1, sal_x
    LI r1, 16
    ST r1, r0, TK_MET
    LI r1, 17                   ; tras una correccion, se empieza por aca
    ST r1, r0, RE_ON
    JMP sal_0

ct_pregunta:                    ; CR_BE cumple todos los ejemplos menos uno: se muestra y se pregunta por ese -> r1 = 0 si la persona lo escribe de nuevo y asi sale una regla ; 2 si ni asi ; 1 si estaba bien
    PUSH lr
    LI r10, CR_BE
    CALL cr_comp                ; (no los cumple todos, pero queda puesta)
    ST r0, r0, CT_I
ctp_l:                          ; cual es?
    CALL ctp_dir
    LI r4, 8
ctp_z:
    ADDI r4, -1
    ST r0, r4, CH
    JNZ r4, ctp_z
    LD r3, r0, TK_NIN
ctp_c:
    ADDI r3, -1
    MOV r4, r1
    ADD r4, r3
    LD r4, r4, 0
    ST r4, r3, CH
    JNZ r3, ctp_c
    CALL correr_cadena
    CALL ctp_dir
    LD r2, r0, TK_NIN
    ADD r1, r2
    LD r1, r1, 0
    LD r2, r0, CH+7
    SUB r1, r2
    JNZ r1, ctp_f
    LD r1, r0, CT_I
    ADDI r1, 1
    ST r1, r0, CT_I
    LD r2, r0, TK_K
    SUB r1, r2
    JNZ r1, ctp_l
    JMP sal_1                   ; (no deberia pasar)
ctp_f:
    CALL ctp_dir                ; (ya dijo que ese esta bien?)
    LD r3, r0, TK_NIN
ctp_y:
    MOV r2, r1
    ADD r2, r3
    LD r2, r2, 0
    LD r4, r3, CT_EX
    SUB r2, r4
    JNZ r2, ctp_q
    ADDI r3, -1
    MOV r2, r3
    ADDI r2, 1
    JNZ r2, ctp_y
    JMP sal_1
ctp_q:
    LI r1, str_ct1
    LD r2, r0, CT_DU
    JZ r2, ctp_d
    LI r1, str_ct0
ctp_d:
    CALL puts
    LD r1, r0, TK_K
    CALL putn
    LI r1, str_ct2
    CALL puts
    LD r1, r0, TK_K
    ADDI r1, -1
    CALL putn
    LI r1, str_ct3
    CALL puts
    CALL cr_ver
    LI r1, str_ct4
    CALL puts
    CALL ctp_dir
    MOV r5, r1
    LD r6, r0, TK_NIN
ctp_e:                          ; "37 5 -> 412 (me da 421)."
    LD r1, r5, 0
    CALL ctp_n
    ADDI r5, 1
    ADDI r6, -1
    MOV r1, r6
    JZ r1, ctp_e1
    LI r1, 32
    CALL putc
    JMP ctp_e
ctp_e1:
    LI r1, str_pca
    CALL puts
    LD r1, r5, 0
    CALL ctp_n
    LI r1, str_ct5
    CALL puts
    LD r1, r0, CH+7
    CALL cr_abs
    JZ r2, ctp_e2
    PUSH r1
    LI r1, 45
    CALL putc
    POP r1
ctp_e2:
    CALL putn
    LI r1, str_ct6
    CALL puts
ctp_p:
    LI r1, str_ct7
    CALL puts
    CALL tk_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, ctp_b
    CALL tk_numeros
    LD r1, r0, TK_CNT
    LD r3, r0, TK_NIN
    ADDI r3, 1
    SUB r1, r3
    JZ r1, ctp_g
    LI r1, str_tk5
    CALL tk_err
    JMP ctp_p
ctp_g:                          ; escrito de nuevo: en su lugar, y a buscar como siempre
    CALL ctp_dir
    LD r3, r0, TK_NIN
ctp_h:
    LD r4, r3, TKN
    MOV r2, r1
    ADD r2, r3
    ST r4, r2, 0
    ADDI r3, -1
    MOV r2, r3
    ADDI r2, 1
    JNZ r2, ctp_h
    CALL pe_borrar              ; (el pendiente tenia el mal escrito)
    ST r0, r0, RE_ON            ; (el metodo que habia servido, servia para el mal escrito)
    ST r0, r0, SG_NH
    CALL tk_buscar
    SHLI r1, 1
    POP lr
    RET
ctp_b:                          ; esta bien: no se pregunta otra vez por ese
    CALL ctp_dir
    LI r2, CT_EX
    LI r3, 4
    CALL copiar
    JMP sal_1
ctp_dir:                        ; -> r1 = direccion del ejemplo CT_I ; usa r2
    LD r1, r0, TK_NIN
    ADDI r1, 1
    LD r2, r0, CT_I
    MUL r1, r2
    ADDI r1, MGEN+4
    RET
ctp_n:                          ; putn, sin perder r5 y r6
    PUSH lr
    PUSH r5
    PUSH r6
    CALL putn
    POP r6
    POP r5
    POP lr
    RET

ct_multiplo:                    ; (cr_pone, sin otra regla para distinguir) si parte una entrada sin usar el resto y ningun ejemplo es multiplo justo, "enteras + 1" y "empezadas" dan
    LI r7, 0                    ;    lo mismo en todos: se pregunta por un multiplo ; (lr guardado ; la regla esta en CX_*)
ctx_l:
    LD r3, r7, CX_OF
    LD r1, r3, 0
    CALL cp_dec
    LD r1, r0, CS_KD
    JNZ r1, ctx_n
    LD r5, r0, CS_I
    LD r1, r0, CR_NI
    MOV r2, r5
    SLT r2, r1
    JZ r2, ctx_n
    LD r2, r7, CX_CO
    LD r1, r2, CX_US+1
    SEQI r1, 255
    JZ r1, ctx_n
    LD r1, r0, CS_C             ; corrimiento 0 o k - 1
    LD r4, r0, CS_K
    MOV r2, r4
    SUB r2, r1
    SEQI r2, 1
    SEQI r1, 0
    OR r1, r2
    JZ r1, ctx_n
    MULI r5, 48
    LD r8, r0, CR_K
    LI r6, 0                    ; r6 = la mayor, r9 = donde
ctx_m:
    ADDI r8, -1
    MOV r1, r5
    ADD r1, r8
    LD r1, r1, CR_V
    MOV r2, r1
    MOD r2, r4
    JZ r2, ctx_n                ; hay uno
    MOV r2, r6
    SLT r2, r1
    JZ r2, ctx_o
    MOV r6, r1
    MOV r9, r8
ctx_o:
    JNZ r8, ctx_m
    MOV r1, r6                  ; ese ejemplo, con esa entrada bajada al multiplo
    MOD r1, r4
    SUB r6, r1
    JZ r6, ctx_n
    LD r2, r0, CR_NI
    LI r3, 0
ctx_p:
    MOV r1, r3
    MULI r1, 48
    MOV r8, r1
    ADD r1, r9
    LD r1, r1, CR_V
    SUB r8, r5
    JNZ r8, ctx_q
    MOV r1, r6
ctx_q:
    ADDI r1, 1
    LD r8, r3, ctx_t
    ST r1, r8, 0
    ADDI r3, 1
    MOV r1, r3
    SUB r1, r2
    JNZ r1, ctx_p
    JMP sal_0
ctx_n:
    ADDI r7, 1
    LD r1, r0, CX_N
    SUB r1, r7
    JNZ r1, ctx_l
    JMP sal_0
ctx_t:      .word TK_HINT, TK_H2, TK_H3

ct_ver:                         ; (cr_ver) r7 = paso: es la suma de un tope o un piso (sigue una constante)? entonces escribe los cuatro pasos juntos: "y = min(8*b + 50, 500)", o "d = min(...)" si
    PUSH lr                     ;    la regla sigue -> r1 = 0 si no es ; 1 era el final ; 2 sigue (CX_H, en el ultimo de los cuatro)
    LD r1, r0, CX_N
    SUB r1, r7
    SLTI r1, 4
    JNZ r1, sal_0
    LD r3, r7, CX_OF+1
    LD r1, r3, 0
    LIW r2, 0xB0000000
    SUB r1, r2
    JNZ r1, sal_0
    LD r4, r3, 1                ; el tope sin la constante de la suma
    LD r5, r7, CX_OF+3
    LD r1, r5, 0
    ANDI r1, 1                  ; 0 tope, 1 piso
    JNZ r1, ctw_p
    LD r8, r5, 3                ; r8 = el tope ; r9 = la constante de la suma
    MOV r9, r8
    SUB r9, r4
    LI r5, str_ctm
    JMP ctw_1
ctw_p:
    LD r9, r5, 2
    MOV r8, r9
    ADD r8, r4
    LI r5, str_cre
ctw_1:
    PUSH r8
    ADDI r3, -1
    PUSH r3
    ST r9, r3, 0                ; (por un rato, en su lugar)
    PUSH r5
    LD r7, r0, CX_H
    PUSH r7
    ADDI r7, 3
    LD r1, r0, CX_N
    ADDI r1, -1
    SUB r1, r7
    JZ r1, ctw_y
    ST r7, r0, CX_H             ; sigue: "d = "
    LI r1, 0
    CALL cve_h
    JMP ctw_3
ctw_y:
    LD r1, r0, CX_PF
    JZ r1, ctw_2
    CALL putnl
ctw_2:
    LI r1, str_crb
    CALL puts
ctw_3:
    POP r7
    ST r7, r0, CX_H
    POP r1
    CALL puts
    CALL cve_s
    POP r3
    ST r0, r3, 0
    LI r1, str_crd
    CALL puts
    POP r1
    CALL putn
    LI r1, 41
    CALL putc
    LD r7, r0, CX_H
    ADDI r7, 3
    ST r7, r0, CX_H
    LD r1, r0, CX_N
    ADDI r1, -1
    SUB r1, r7
    JZ r1, ctw_4
    LI r1, 2
    JMP sal_x
ctw_4:
    CALL putnl
    JMP sal_1

str_ct0:    .str "Una regla mas larga cumple los "
str_ct1:    .str "Ninguna regla cumple los "
str_ct2:    .str ", pero esta cumple "
str_ct3:    .str ":\n"
str_ct4:    .str "El que no cumple: "
str_ct5:    .str " (me da "
str_ct6:    .str ").\n"
str_ct7:    .str "Si esta mal escrito, escribilo de nuevo (entradas y salida) ; si esta bien, Enter vacio: "
str_ctm:    .str "min("

ct_opina:                       ; (cr_revisa, con una cadena corta de la voraz ; lr guardado) segunda opinion: el buscador de columnas, en una vuelta muy corta, llega a una regla
    LD r1, r0, TK_HINT          ;    que da distinto en alguna entrada parecida a las de los ejemplos? la cadena queda, pero se pregunta por esa entrada -> r1 = 1
    LD r2, r0, CL_SUB
    OR r1, r2
    LD r2, r0, SG_NH            ; (hasta 2 en la sesion, como tk_segunda)
    SHRI r2, 1
    OR r1, r2
    JNZ r1, sal_1
    CALL cr_vale
    JNZ r1, sal_x
    LI r1, P_EST
    LI r2, MF_BK
    CALL cto_c
    LIW r1, 15000000
    CALL ct_salva
    CALL cr_ini
    ST r0, r0, CU_IX
    ST r0, r0, CU_LV
    LD r1, r0, CT_PA
    CALL cr_base
    CALL ct_repone
    LI r1, MF_BK
    LI r2, P_EST
    CALL cto_c
    LD r1, r0, CR_HAY
    JZ r1, sal_1
    ST r0, r0, CT_I
cto_l:                          ; la cadena, en cada entrada de sondeo
    LD r5, r0, CT_I
    LD r1, r0, CR_NV
    SUB r1, r5
    JZ r1, sal_1
    LI r4, 8
cto_z:
    ADDI r4, -1
    ST r0, r4, CH
    JNZ r4, cto_z
    LD r3, r0, CR_NI
cto_e:
    ADDI r3, -1
    MOV r1, r3
    MULI r1, 48
    ADD r1, r5
    LD r1, r1, CR_V+20
    ST r1, r3, CH
    JNZ r3, cto_e
    CALL correr_cadena
    LD r5, r0, CT_I
    LD r1, r5, CR_P1
    LD r2, r0, CH+7
    ADDI r5, 1
    ST r5, r0, CT_I
    MOV r3, r1
    SUB r3, r2
    JZ r3, cto_l
    SEQI r1, 65535
    LI r3, 59999
    SLT r3, r2
    OR r1, r3
    JNZ r1, cto_l
    ADDI r5, -1
    CALL cr_pide
    LD r1, r0, SG_NH
    ADDI r1, 1
    ST r1, r0, SG_NH
    JMP sal_1
cto_c:
    LI r3, 160
    JMP copiar

ct_duda:                        ; (fin de tk_buscar, con una regla ; lr guardado) hay otra mucho mas sencilla que cumple todos los ejemplos menos uno? quiza ese esta mal escrito, y la
    LD r1, r0, TK_MET           ;    que salio es una vuelta para cumplirlo: se pregunta -> r1 = 0 si queda una regla
    SEQI r1, 0                  ; (de memoria: no)
    LD r2, r0, TK_K
    SLTI r2, 9
    OR r1, r2
    LD r2, r0, CZ_ON
    OR r1, r2
    LD r2, r0, CL_SUB           ; (ni en una busqueda interna)
    OR r1, r2
    LD r2, r0, PQ_MU            ; (ni en la segunda opinion)
    OR r1, r2
    LD r2, r0, MI_US            ; (ni corrigiendo una que ya sabia: ese ejemplo es el que se acaba de corregir)
    OR r1, r2
    JNZ r1, sal_0
    LD r1, r0, CR_PM            ; lo que cuesta: si es del buscador de columnas, su puntaje ; si no, segun sus instrucciones
    LD r2, r0, CR_ON
    JNZ r2, ctd_1
    LI r5, 0                    ; r5 = bits
    LI r7, NSLOT                ; r7 = modulo
ctd_w:
    ADDI r7, -1
    LD r8, r7, P_EST
    LD r1, r7, P_NC
    MUL r8, r1                  ; r8 = instrucciones que faltan
    MOV r9, r7
    SHLI r9, 4                  ; r9 = donde
ctd_i:
    JZ r8, ctd_x
    ADDI r8, -1
    LD r4, r9, P_MODS
    ADDI r9, 1
    MOV r1, r4
    SHRI r1, 24
    LIW r2, 0xEFFFFFF2          ; 2 por cada una que dice algo (todas menos MOV, ST y RET) ...
    SHR r2, r1
    ANDI r2, 1
    SHLI r2, 1
    ADD r5, r2
    MOV r2, r1                  ; ... y los bits del numero, si lleva: LI, y de ADDI a DIVI
    SEQI r2, 1
    ADDI r1, -16
    SLTI r1, 11
    OR r1, r2
    JZ r1, ctd_i
    ANDI r4, 65535
    MOV r1, r4
    SHRI r1, 15
    JZ r1, ctd_b
    XORI r4, 65535
ctd_b:
    MOV r1, r4
    CALL cr_bits
    ADD r5, r1
    JMP ctd_i
ctd_x:
    JNZ r7, ctd_w
    MOV r1, r5
ctd_1:
    ST r1, r0, CT_CO
    SLTI r1, 16
    JNZ r1, sal_0
    LI r1, CA_REG               ; todo lo que hace falta para dejarla como estaba
    LI r2, CA_RB
    CALL mt_guardar
    LIW r1, 12000000
    CALL ct_salva
    CALL ct_mitades
    JZ r1, ctd_v
    LD r1, r0, CR_LGD           ; esa, y decir cual no cumple y que dice (lo que dicen las otras, o un error al escribir: 5 bits): tiene que ser mas corto, y no por un bit
    SHRI r1, 2
    MOV r2, r1
    SLTI r2, 5
    JNZ r2, ctd_z
    LI r1, 5
ctd_z:
    LD r2, r0, CT_PM
    ADD r1, r2
    ADDI r1, 1
    LD r2, r0, CT_CO
    ST r1, r0, CT_CO
    SLT r1, r2
    JZ r1, ctd_v
    LD r1, r0, CR_ON
    JNZ r1, ctd_p
    LI r1, CR_BE                ; (la que hay puede ser una vuelta larga para algo sencillo que los cumple todos)
    LI r2, CT_BE
    CALL ctd_c
    LI r1, 0
    CALL ct_busca
    JZ r1, ctd_y
    LD r1, r0, CT_CO
    LD r2, r0, CR_PM
    SLT r1, r2
    JZ r1, ctd_v
ctd_y:
    LI r1, CT_BE
    LI r2, CR_BE
    CALL ctd_c
ctd_p:
    LI r1, 1
    ST r1, r0, CT_DU
    CALL ct_pregunta
    MOV r2, r1
    SEQI r2, 1
    JZ r2, sal_x
ctd_v:
    CALL ct_repone
    LI r1, CA_REG
    LI r2, CA_RB
    CALL mt_volver
    JMP sal_0
ctd_c:
    LI r3, 32
    JMP copiar

; =====================================================================
;  tk63: SEGUNDO BLOQUE DE PROGRAMA.  Lo que no entra antes de VARS (0x4000): el sector n del disco va a la direccion n * 256, igual que
;  el primero, y lo lee tk_iniciar.  De 0x6800 a 0x7EFF (sectores 104 a 126) ; despues, la pila.
; =====================================================================
.equ B2_SEC,  95
.equ B2_FIN,  127
.tope 0x4000                    ; (tk66) VARS

.org 0x4108
; (tk66, otra parte: aprender mientras se usa)
.equ MI_E,     0x4ED0           ; la entrada que se corrigio (3)
.equ MI_I,     0x4ED3
.equ MI_KM,    0x4EE0           ; los ejemplos de ahora (96, como MGEN), mientras vuelve la regla de antes

mi_suma:                        ; -> r1 = la suma de control de la mision que esta en MI_BUF (778 palabras) y de su lugar en el directorio (r6: nombre, entradas, ejemplos)
    LI r1, 0
    LI r2, 778
mis_l:
    ADDI r2, -1
    LI r3, MI_BUF
    ADD r3, r2
    LD r3, r3, 0
    MULI r1, 3
    ADD r1, r3
    JNZ r2, mis_l
    LI r2, 9
mis_d:
    MOV r3, r6
    ADD r3, r2
    LD r3, r3, 0
    MULI r1, 3
    ADD r1, r3
    ADDI r2, -1
    JNZ r2, mis_d
    RET

mi_saca:                        ; hay 15 ejemplos o mas? saca de los que la regla cumple, uno si y otro no, hasta que queden 12 (asi entran los nuevos)
    PUSH lr
    LD r1, r0, TK_K
    SLTI r1, 15
    LD r2, r0, CZ_ON
    OR r1, r2
    JNZ r1, sal_x
    LD r1, r0, CH+7             ; (lo ultimo que contesto hace falta despues)
    PUSH r1
    ST r0, r0, MI_I
msa_l:
    LD r1, r0, TK_K
    MOV r2, r1
    SLTI r2, 13
    LD r3, r0, MI_I
    SLT r3, r1
    XORI r3, 1
    OR r2, r3
    JNZ r2, msa_f
    CALL msa_dir
    MOV r1, r5
    LI r2, PQ_X
    CALL pq_tres
    CALL pq_corre
    CALL msa_dir
    LD r2, r0, MI_I
    ADDI r2, 1
    ST r2, r0, MI_I
    MOV r3, r5
    ADD r3, r6
    LD r2, r3, -1               ; la salida del ejemplo
    SUB r2, r1
    JNZ r2, msa_l               ; (este no lo cumple: queda)
    LD r4, r0, TK_K             ; los que siguen, un lugar para abajo
    MUL r4, r6
    ADDI r4, MGEN+4
msa_c:
    MOV r2, r3
    SUB r2, r4
    JZ r2, msa_s
    LD r2, r3, 0
    ST r2, r5, 0
    ADDI r3, 1
    ADDI r5, 1
    JMP msa_c
msa_s:
    LD r2, r0, TK_K
    ADDI r2, -1
    ST r2, r0, TK_K
    JMP msa_l
msa_f:
    POP r1
    ST r1, r0, CH+7
    POP lr
    RET
msa_dir:                        ; -> r5 = donde esta el ejemplo MI_I, r6 = palabras por ejemplo ; no usa r1
    LD r6, r0, TK_NIN
    ADDI r6, 1
    LD r5, r0, MI_I
    MUL r5, r6
    ADDI r5, MGEN+4
    RET

mi_cerca:                       ; (pq_comun, corrigiendo una que ya sabia) r4 = cual -> PQ_Q = cerca de la entrada que se corrigio: un cuarto (o la mitad) de camino
    LD r7, r0, CR_K             ;    hacia otro ejemplo, o lo mismo para el otro lado: ahi es donde la regla no sabe
    MOV r9, r4
    SHRI r9, 1
    MOV r11, r9
    ANDI r11, 1
    XORI r11, 1
    ADDI r11, 1                 ; r11 = 2: un cuarto ; 1: la mitad
    MOD r9, r7
    ANDI r4, 1
    LI r6, 0
mce_l:
    LD r1, r6, MI_E
    LD r2, r9, CR_V
    MOV r5, r1
    SLT r5, r2                  ; r5 = 1: el otro es mayor
    MOV r3, r2
    SUB r3, r1
    JNZ r5, mce_1
    MOV r3, r1
    SUB r3, r2
mce_1:
    ADDI r3, 3
    SHR r3, r11
    XOR r5, r4
    JZ r5, mce_2
    ADD r1, r3
    JMP mce_4
mce_2:
    MOV r2, r1
    SLT r2, r3
    JZ r2, mce_3
    MOV r3, r1
mce_3:
    SUB r1, r3
mce_4:
    ST r1, r6, PQ_Q
    ADDI r9, 48
    ADDI r6, 1
    MOV r1, r6
    SEQI r1, 3
    JZ r1, mce_l
    JMP pqe_p

mi_falla:                       ; (tk_nq) con esos ejemplos no sale: vuelve la regla de antes, y los ejemplos nuevos quedan para la proxima
    LI r1, MGEN
    LI r2, MI_KM
    LI r3, 96
    CALL copiar
    LI r1, 1
    CALL mi_datos
    LI r1, CA_REG
    LI r2, MI_BUF
    CALL mt_volver
    LI r1, MI_KM
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    ST r0, r0, PQ_ON
    LI r1, str_mi14
    CALL puts
    JMP rt_falla                ; tk71
str_mi14:   .str "(con esos todavia no me sale: sigo con la de antes, y me los guardo)\n"

pq_reves:                       ; (pq_elige) hay una entrada que en ningun ejemplo es la mas grande, y podria serlo? una asi: ella en lo mayor que se vio, y las
    PUSH lr                     ;    otras en lo menor -> r1 = 0 si hay, en PQ_Q.  Hasta ahi "a - b" y "la distancia entre a y b" dan lo mismo ; y "el mayor
    LD r2, r0, PQ_AT            ;    de los tres" y "el mayor de a y b" tambien.  (con ese ejemplo ya lo fue: no la repite)
    MOV r12, r2
    ANDI r12, 24
    MOV r1, r12
    SEQI r1, 24                 ; (contesto que no sabe, y ya la hizo)
    JNZ r1, sal_1
    ANDI r12, 8
    SEQI r12, 0                 ; r12 = 1: todavia no contesto "no se"
    ORI r2, 16
    ST r2, r0, PQ_AT
    LD r10, r0, TK_NIN
pqu_e:
    JZ r10, sal_1
    ADDI r10, -1                ; r10 = la que se mira
    LD r8, r0, CR_K
pqu_l:
    ADDI r8, -1
    LI r7, 0                    ; r7 = la mas grande de las otras, en este ejemplo
    LD r5, r0, TK_NIN
pqu_o:
    ADDI r5, -1
    MOV r3, r5
    MULI r3, 48
    ADD r3, r8
    LD r2, r3, CR_V
    MOV r1, r5
    SUB r1, r10
    JNZ r1, pqu_1
    MOV r6, r2                  ; r6 = ella
    LI r2, 0
pqu_1:
    MOV r1, r7
    SLT r1, r2
    JZ r1, pqu_2
    MOV r7, r2
pqu_2:
    JNZ r5, pqu_o
    SLT r7, r6
    JNZ r7, pqu_e               ; en este es la mas grande: no
    JNZ r8, pqu_l
    LD r11, r10, CR_MX          ; r11 = lo mayor que se vio de ella
    LD r5, r0, TK_NIN
pqu_q:
    ADDI r5, -1
    ST r11, r5, PQ_Q
    MOV r1, r5
    SUB r1, r10
    JZ r1, pqu_3
    CALL pq_resto               ; r9 = la menor de esa entrada ; o un tercio, si ella no llega al doble ("b - a" y "b mod a" son lo mismo ahi) ;
    MOV r2, r9                  ;    si ya dijo "no se" (a la mitad de lo menor: quiza no existe), solo si hace falta para que sea la mas grande
    SHL r2, r12
    SLT r2, r11
    JNZ r2, pqu_p
    MOV r2, r12                 ;    (y ahi, la mitad y no un tercio: menos lejos)
    ADDI r2, 2
    ADDI r9, 2
    DIV r9, r2
pqu_p:
    ST r9, r5, PQ_Q
    SLT r9, r11                 ; (se cruzan?)
    JZ r9, pqu_e
pqu_3:
    JNZ r5, pqu_q
    JMP sal_0

pq_enter:                       ; Enter: esta bien ; si la pregunta era abierta ("Cuanto da con ..."), no sabe
    CALL pq_abre
    JZ r1, tk_conf
    CALL pq_nos1
    JMP tk_pr

pq_medio:                       ; r4 = cual -> PQ_Q = el punto medio entre dos ejemplos (las dos ultimas cifras aparte: entre 1035 y 1250, 1142)
    LD r7, r0, CR_K
    MOV r9, r4
    MOD r9, r7                  ; r9 = uno
    MOV r8, r4
    DIV r8, r7
    ADD r8, r9
    ADDI r8, 1
    MOD r8, r7                  ; r8 = otro
    LI r6, 0
pqm_l:
    LD r1, r9, CR_V
    LD r2, r8, CR_V
    MOV r3, r1
    MODI r3, 100
    MOV r5, r2
    MODI r5, 100
    ADD r5, r3
    SHRI r5, 1
    DIVI r1, 100
    DIVI r2, 100
    ADD r1, r2
    SHRI r1, 1
    MULI r1, 100
    ADD r1, r5
    ST r1, r6, PQ_Q
    ADDI r9, 48
    ADDI r8, 48
    ADDI r6, 1
    MOV r1, r6
    SEQI r1, 3
    JZ r1, pqm_l
    RET


.tope 0x4200

.org 0x4230
; =====================================================================
;  tk66: MISIONES CON NOMBRE.  Lo que la persona ensena se guarda entero con un nombre, y otro dia alcanza con escribir ese nombre para usarlo:
;  "cajas" -> "cajas (entradas ; ...): 50" -> "= 450".  Se corrige usandola: "no", y cuanto tenia que dar ; busca de nuevo con los ejemplos de siempre y ese.
;  Una mision es todo lo que hace falta para usar la regla, mostrarla y corregirla: la tabla CA_REG (778 palabras, la misma de las correcciones, con los
;  ejemplos adentro), en 4 sectores ; hay lugar para 16, y un directorio (sector 136) con el nombre, las entradas, los ejemplos y una suma de control.
; =====================================================================
.equ MI_DIR,   0xEEF0           ; el directorio: 16 lugares de 16 palabras: marca (0 = libre), nombre (5 palabras, 20 letras), 0, entradas, ejemplos, reservados, suma
.equ MI_SEC,   136              ; su sector ; la mision i, en MI_SEC + 4 + 4 * i
.equ MI_MAR,   0x4E494D
.equ MI_BUF,   0xB000           ; una mision (4 sectores) ; (fuera de una busqueda no lo usa nadie)
.equ MI_NOM,   0x4EC0           ; el nombre de esta sesion (5 palabras y un 0) ; 0 = no tiene
.equ MI_T,     0x4EC6           ; el nombre que se acaba de escribir (5 y un 0)
.equ MI_US,    0x4ECC           ; 1 = se esta usando una que ya sabia
.equ MI_CA,    0x4ECD           ; 1 = cambio
.equ MI_BO,    0x4ECE           ; 1 = empezaba con - (olvidarla)
.equ MI_N,     0x4ECF           ; cual de las 16
.equ MI_GU,    0x4ED4           ; no 0 = en esta sesion se guardo con nombre

mi_dirs:                        ; r1 = 1 leer, 2 escribir: el directorio
    LI r2, MI_SEC
    LI r3, MI_DIR
    LI r4, 1
mi_disco:                       ; r2 = sector, r3 = direccion, r4 = cuantos
    ST r2, r0, DISK_SEC
    ST r3, r0, DISK_ADDR
    ST r1, r0, DISK_CMD
    ADDI r2, 1
    ADDI r3, 256
    ADDI r4, -1
    JNZ r4, mi_disco
    RET
mi_datos:                       ; r1 = 1 leer, 2 escribir: la mision MI_N
    LD r2, r0, MI_N
    SHLI r2, 2
    ADDI r2, MI_SEC+4
    LI r3, MI_BUF
    LI r4, 4
    JMP mi_disco

mi_inicio:                      ; al arrancar: que sabe hacer
    PUSH lr
    LI r1, 1
    CALL mi_dirs
    LI r6, MI_DIR
    LI r5, 0
mii_l:
    LD r1, r6, 0
    LIW r2, MI_MAR
    SUB r1, r2
    JZ r1, mii_s
    ST r0, r6, 0                ; (sin la marca, no hay nada)
    JMP mii_n
mii_s:
    ST r0, r6, 6
    LI r1, str_mi0
    JZ r5, mii_p
    LI r1, str_mi1
mii_p:
    CALL puts
    MOV r1, r6
    ADDI r1, 1
    CALL puts
    ADDI r5, 1
mii_n:
    ADDI r6, 16
    MOV r1, r6
    LI r2, MI_DIR+256
    SUB r1, r2
    JNZ r1, mii_l
    JZ r5, sal_x
    LI r1, str_mi2
    CALL puts
    POP lr
    RET

mi_pregunta:                    ; la primera pregunta (con algo que ya sabe, tambien vale un nombre)
    LI r1, str_tk1
    LI r2, MI_DIR
mip_l:
    LD r3, r2, 0
    JNZ r3, mip_s
    ADDI r2, 16
    MOV r3, r2
    LI r4, MI_DIR+256
    SUB r3, r4
    JNZ r3, mip_l
    JMP puts
mip_s:
    LI r1, str_mi3
    JMP puts

mi_lee:                         ; la linea que se escribio: es un nombre? -> r1 = 0 no (solo numeros) ; queda en MI_T, en minusculas
    LI r2, 6
mil_z:
    ADDI r2, -1
    ST r0, r2, MI_T
    JNZ r2, mil_z
    ST r0, r0, MI_BO
    LD r4, r0, TK_LEN
mil_f:                          ; r4 = donde termina, sin los espacios del final
    JZ r4, mil_x
    LD r1, r4, TKB-1
    SEQI r1, 32
    JZ r1, mil_0
    ADDI r4, -1
    JMP mil_f
mil_0:
    LI r3, 0
mil_i:                          ; r3 = donde empieza
    LD r1, r3, TKB
    SEQI r1, 32
    ADD r3, r1
    JNZ r1, mil_i
    LD r1, r3, TKB
    SEQI r1, 45
    ST r1, r0, MI_BO
    ADD r3, r1
    LI r5, 0                    ; r5 = letras, r6 = 1: hay algo que no es numero
    LI r6, 0
mil_l:
    MOV r1, r3
    SLT r1, r4
    JZ r1, mil_e
    LD r1, r3, TKB
    ADDI r3, 1
    MOV r2, r1
    ADDI r2, -48
    SLTI r2, 10
    MOV r7, r1
    SEQI r7, 32
    OR r2, r7
    XORI r2, 1
    OR r6, r2
    MOV r2, r1                  ; mayusculas
    ADDI r2, -65
    SLTI r2, 26
    SHLI r2, 5
    ADD r1, r2
    MOV r2, r5
    SLTI r2, 20
    JZ r2, mil_l
    MOV r2, r5
    ANDI r2, 3
    SHLI r2, 3
    SHL r1, r2
    MOV r2, r5
    SHRI r2, 2
    LD r7, r2, MI_T
    OR r7, r1
    ST r7, r2, MI_T
    ADDI r5, 1
    JMP mil_l
mil_e:
    MOV r1, r6
    RET
mil_x:
    LI r1, 0
    RET

mi_busca:                       ; el nombre MI_T -> r1 = 1 si esta: MI_N, y r6 = su lugar en el directorio
    LI r5, 16
    LI r6, MI_DIR+256
mib_l:
    ADDI r6, -16
    ADDI r5, -1
    LD r1, r6, 0
    JZ r1, mib_n
    LI r4, 5
mib_p:
    MOV r2, r6
    ADD r2, r4
    LD r2, r2, 0
    LD r3, r4, MI_T-1
    SUB r2, r3
    JNZ r2, mib_n
    ADDI r4, -1
    JNZ r4, mib_p
    ST r5, r0, MI_N
    LI r1, 1
    RET
mib_n:
    JNZ r5, mib_l
    LI r1, 0
    RET

mi_guarda_nom:                  ; MI_NOM = MI_T
    LI r1, MI_T
    LI r2, MI_NOM
mi_seis:
    LI r3, 6
    JMP copiar

; ---- (sigue modo_teclado: saltos, no llamadas)
mi_nom:                         ; en la primera pregunta escribio un nombre
    CALL ov_busca               ; tk68: una cuenta, o el nombre de una grande?
    LD r2, r0, MI_BO
    JNZ r2, mi_olvida
    JNZ r1, mi_usa
mi_nose:                        ; no la sabe: queda anotado, para cuando la aprenda
    CALL mi_guarda_nom
    LI r1, str_mi4
    CALL puts
    JMP tk_pq2
mi_olvida:
    ST r0, r0, MI_NOM           ; (si antes habia escrito uno que no sabia, ya no va)
    JZ r1, tk_pq
    ST r0, r6, 0
    LI r1, 2
    CALL mi_dirs
    LI r1, str_mi5
    CALL puts
    JMP tk_pq
mi_usa:
    LI r1, 1
    CALL mi_datos
    CALL mi_suma
    LD r2, r6, 10
    SUB r1, r2
    ST r0, r6, 0
    JNZ r1, mi_nose             ; (se arruino en el disco)
    LIW r1, MI_MAR
    ST r1, r6, 0
    LI r1, CA_REG
    LI r2, MI_BUF
    CALL mt_volver
    LD r1, r6, 7
    ST r1, r0, TK_NIN
    LD r1, r6, 8
    ST r1, r0, TK_K
    LD r1, r6, 9
    ST r1, r0, TK_NT
    LI r1, NMIS
    ST r1, r0, P_MIS
    LI r1, 1
    ST r1, r0, MI_US
    CALL mi_guarda_nom
    LD r1, r0, RT_ON            ; tk71: (el robot con dos motores cambia de una a otra todo el tiempo: callado)
    JNZ r1, tk_pr
    LI r1, MI_NOM
    CALL puts
    LI r1, str_mi6
    CALL puts
    CALL tk_ver
    JMP tk_pr

mi_pide:                        ; (tk_pr) pide una entrada
    LD r1, r0, MI_US
    JNZ r1, mid_1
    LI r1, str_tk8
    JMP puts
mid_1:
    PUSH lr
    LI r1, MI_NOM
    CALL puts
    LI r1, str_mi7
    CALL puts
    POP lr
    RET

mi_linea:                       ; (tk_pr) lee la entrada ; usando una que ya sabia, "no" es que lo ultimo estaba mal
    PUSH lr
    CALL tk_linea
rb_s4:
    LD r2, r0, TK_LEN
    SEQI r2, 0
    LD r3, r0, MI_US
    SEQI r3, 0
    OR r2, r3
    JNZ r2, mln_x
    LD r2, r0, TKB
    ORI r2, 32
    SEQI r2, 110
    JNZ r2, mi_no
mln_x:
    POP lr
    RET
mi_no:
    POP lr                      ; (vuelve a modo_teclado, no a tk_pr)
    CALL mi_saca
    LI r1, TKS
    LI r2, MI_E
    CALL pq_tres
    LI r1, str_mi8
    CALL puts
    CALL tk_linea
rb_s5:
    ADDI r1, 1
    JZ r1, tk_eof
    CALL tk_numeros
    LD r1, r0, TK_CNT
    SEQI r1, 1
    JZ r1, tk_pr
    LI r1, 1
    ST r1, r0, PQ_ON
    ST r1, r0, MI_CA
    JMP tk_cx

mi_da:                          ; (tk_ok2) usando una que ya sabia: lo que da, sin preguntar si esta bien ; y si alguna entrada cae fuera de lo que mostraron los ejemplos
    LI r1, str_tka
    CALL puts
    LD r1, r0, CH+7
    CALL putn
    LD r8, r0, TK_NIN
    MOV r9, r8
    ADDI r9, 1                  ; r9 = palabras por ejemplo
mia_c:
    ADDI r8, -1
    LD r7, r8, TKS              ; r7 = la entrada ; r5 = 1: algun ejemplo la tiene o es menor ; r6 = 1: o es mayor
    LI r5, 0
    LI r6, 0
    LD r4, r0, TK_K
    MOV r3, r8
    ADDI r3, MGEN+4
mia_l:
    LD r1, r3, 0
    MOV r2, r7
    SLT r2, r1                  ; entrada < ejemplo
    OR r6, r2
    SLT r1, r7                  ; ejemplo < entrada
    OR r5, r1
    OR r1, r2
    XORI r1, 1                  ; iguales
    OR r5, r1
    OR r6, r1
    ADD r3, r9
    ADDI r4, -1
    JNZ r4, mia_l
    AND r5, r6
    JZ r5, mia_f
    JNZ r8, mia_c
    JMP mia_x
mia_f:
    LI r1, str_mi9
    CALL puts
mia_x:
    CALL aj_mas                 ; tk70
    JMP tk_pr

mi_fin:                         ; (Enter vacio en tk_pr, con una regla) guardarla con nombre
    LD r1, r0, MI_US
    JZ r1, mif_1
    LD r1, r0, MI_CA
    JNZ r1, mif_g
    ST r0, r0, TK_CONF          ; usada y sin cambios: nada que guardar
    JMP tk_fin
mif_1:
    LD r1, r0, MI_NOM
    JNZ r1, mif_g
    LI r1, str_mi10
    CALL puts
    CALL tk_linea
rb_s6:
    ADDI r1, 1
    JZ r1, mif_e
    CALL mi_lee
    JZ r1, tk_fin
    CALL mi_guarda_nom
    JMP mif_g
mif_e:                          ; (se cerro la entrada)
    CALL putnl
    JMP tk_fin
mif_g:
    LI r1, MI_NOM               ; el lugar que ya tenia, o uno libre
    LI r2, MI_T
    CALL mi_seis
    CALL mi_busca
    JNZ r1, mif_h
    LI r5, 0
    LI r6, MI_DIR
mif_l:
    LD r1, r6, 0
    JZ r1, mif_n
    ADDI r6, 16
    ADDI r5, 1
    MOV r1, r5
    SEQI r1, 16
    JZ r1, mif_l
    LI r1, str_mi11
    CALL puts
    JMP tk_fin
mif_n:
    ST r5, r0, MI_N
mif_h:
    LI r1, CA_REG
    LI r2, MI_BUF
    CALL mt_guardar
    LI r1, 2
    CALL mi_datos
    LIW r1, MI_MAR
    ST r1, r6, 0
    LI r1, MI_NOM
    MOV r2, r6
    ADDI r2, 1
    CALL mi_seis
    LD r1, r0, TK_NIN
    ST r1, r6, 7
    LD r1, r0, TK_K
    ST r1, r6, 8
    LD r1, r0, TK_NT
    ST r1, r6, 9
    CALL mi_suma
    ST r1, r6, 10
    LI r1, 2
    CALL mi_dirs
    ST r1, r0, MI_GU            ; (2)
    LI r1, str_mi12
    CALL puts
    LI r1, MI_NOM
    CALL puts
    LI r1, str_mi13
    CALL puts
    JMP tk_fin

str_mi0:    .str "Se hacer: "
str_mi1:    .str ", "
str_mi2:    .str ". (escribi el nombre y la uso ; con un - adelante la olvido)\n"
str_mi3:    .str "Cuantas entradas tiene tu problema (1, 2 o 3 ; o el nombre de algo que ya se hacer)? "
str_mi4:    .str "No se hacer eso todavia. Ensename: Cuantas entradas tiene (1, 2 o 3)? "
str_mi5:    .str "[olvidada]\n"
str_mi6:    .str ":\n"
str_mi7:    .str " (entradas ; Enter = terminar ; no = esta mal): "
str_mi8:    .str "Cuanto tenia que dar? "
str_mi9:    .str " (fuera de lo que vi)"
str_mi10:   .str "Como se llama? (para usarla otro dia ; Enter = sin nombre): "
str_mi11:   .str "No me queda lugar: olvida alguna (- y el nombre).\n"
str_mi12:   .str "[guardada: "
str_mi13:   .str "]\n"
rt_falla:                       ; tk71: (mi_falla) el robot con dos motores: mejor la olvida y la aprende de nuevo (rt_olvida)
    LD r1, r0, RT_ON
    JZ r1, tk_pr
    ST r1, r0, RT_FA
    JMP tk_pr
.tope 0x4400

; ===== tk67 (otra parte) =====
.equ CF_ON,    0x5F50           ; 1 = se esta probando una forma
.equ CF_HA,    0x5F51           ; la regla instalada salio de una forma ...
.equ CF_PU,    0x5F52           ; ... y lo que cuesta decirla (bits)
.equ CF_ST,    0x5F53           ; la forma: donde estan sus pasos, cuantos, las columnas de la suma (bits)
.equ CF_N,     0x5F54
.equ CF_MA,    0x5F55
.equ CF_M,     0x5F56           ; que columnas (en base CP_N0)
.equ CF_NV,    0x5F57           ; nivel
.equ CF_NP,    0x5F58           ; cuantos numeros distintos tiene
.equ CF_F,     0x5F59           ; la de fabrica que sigue
.equ CF_L,     0x5F5A
.equ CF_P,     0x5F5B           ; que numero cambia, y por cual ; y el segundo
.equ CF_X,     0x5F5C
.equ CF_Q,     0x5F5D
.equ CF_Y,     0x5F5E
.equ CF_V,     0x5F60           ; los numeros de la forma (12) ...
.equ CF_W,     0x5F6C           ; ... y los que se prueban (12)
.equ CR_GD,    0x5F5F           ; (cr_lgd) el divisor comun de lo que se separan las salidas
.equ CF_PAS,   260000000
.equ CF_L0,    0x5E1E           ; desde que paso se hace ; (estas dos, lejos de PQ_S: las entradas de sondeo son hasta 28, y su segunda tabla llega a 0x5F4F)
.equ CF_FI,    0x5E1F           ; en que paso entra el numero que cambia (99: no se sabe)
.equ CF_CN,    0x3A1            ; clases con numero: partir, multiplo, el mayor con un numero, cambio de base, i * k + j
.equ CF_CJ,    0x21E            ; clases con otra columna: dividir, juntar, producto, mayor o distancia, i * k + j
.org 0x5F78
cf_inicio:                      ; (al arrancar) lo que en el disco va en otro lado: las formas de fabrica (0x8000), y parte del programa (0x5900, 0xF000)
    LI r2, 4
cfi_l:
    ADDI r2, -1
    LD r1, r2, cfi_s
    ST r1, r0, DISK_SEC
    LD r1, r2, cfi_d
    ST r1, r0, DISK_ADDR
    LI r1, 1
    ST r1, r0, DISK_CMD
    JNZ r2, cfi_l
    RET
cfi_s:      .word CF_SEC, CF_SEC+1, CF_SEC+2, 89
cfi_d:      .word 0x8000, 0x8100, 0xF000, 0x5900

cf_dec:                         ; el paso CF_L de la forma -> CS_*, con las columnas y los numeros de ahora -> r1 = 0 si puede ser
    PUSH lr
    LD r1, r0, CF_ST
    LD r2, r0, CF_L
    ADD r1, r2
    LD r1, r1, 0
    CALL cp_dec
    MOV r6, r1                  ; r6 = clase
    LI r2, CF_CN
    SHR r2, r1
    ANDI r2, 1
    JZ r2, cfd_c
    LD r7, r0, CS_K             ; r7, r8 = los de la forma
    LD r8, r0, CS_C
    MOV r1, r7
    CALL cf_n
    ST r1, r0, CS_K
    MOV r9, r1                  ; r9 = el de ahora
    JNZ r6, cfd_o
    JZ r8, cfd_o                ; (partir sin corrimiento: tambien es un numero, 0)
    ADDI r1, -1                 ; partir: el corrimiento sigue siendo k - 1, o k / 2
    MOV r2, r7
    ADDI r2, -1
    SUB r2, r8
    JZ r2, cfd_s
    MOV r1, r9
    SHRI r1, 1
    MOV r2, r7
    SHRI r2, 1
    SUB r2, r8
    JZ r2, cfd_s
cfd_o:
    MOV r1, r8
    CALL cf_n
    MOV r2, r1
    SEQI r6, KR
    JNZ r6, cfd_s
    SLT r2, r9                  ; (uno propio: menor que k)
    JZ r2, sal_1
cfd_s:
    ST r1, r0, CS_C
cfd_c:
    LD r1, r0, CS_I
    CALL cp_col
    ST r1, r0, CS_I
    LD r2, r0, CS_KD
    LI r1, CF_CJ
    SHR r1, r2
    ANDI r1, 1
    JZ r1, cfd_j
    LD r1, r0, CS_J
    CALL cp_col
cfd_j:
    ST r1, r0, CS_J
    JMP sal_0

cf_n:                           ; r1 = un numero de la forma -> r1 = el de ahora ; si no estaba, a la lista ; usa r2, r3
    LI r2, 0
cfq_l:
    LD r3, r0, CF_NP
    SUB r3, r2
    JZ r3, cfq_n
    LD r3, r2, CF_V
    SUB r3, r1
    JZ r3, cfq_e
    ADDI r2, 1
    JMP cfq_l
cfq_e:
    LD r3, r0, CF_P             ; (el que esta cambiando: en que paso entra)
    SUB r3, r2
    JNZ r3, cfq_f
    LD r3, r0, CF_FI
    SLTI r3, 16
    JNZ r3, cfq_f
    LD r3, r0, CF_L
    ST r3, r0, CF_FI
cfq_f:
    LD r1, r2, CF_W
    RET
cfq_n:
    MOV r3, r2                  ; (hasta 12)
    SLTI r3, 12
    JZ r3, cfq_x
    ST r1, r2, CF_V
    ST r1, r2, CF_W
    ADDI r2, 1
    ST r2, r0, CF_NP
cfq_x:
    RET
cf_tiempo:                      ; -> r1 = 1 si queda tiempo
    LD r1, r0, CLOCK
    LD r2, r0, CR_TOP
    SLT r1, r2
    RET

cf_lista:                       ; r1 = cual -> r1 = ese numero (0: no hay mas) ; nivel 2: todos, de 2 a 1023 ; si no, los de lo aprendido y los comunes
    LD r2, r0, CF_NV
    SEQI r2, 2
    JZ r2, cfl_c
    ADDI r1, 2
    MOV r2, r1
    SHRI r2, 10
    JNZ r2, cfl_0
    RET
cfl_c:
    LD r2, r0, LB_NN
    MOV r3, r1
    SLT r3, r2
    JZ r3, cfl_d
    LD r1, r1, LB_NU
    RET
cfl_d:
    SUB r1, r2
    MOV r3, r1
    SLTI r3, CR_LFC
    JZ r3, cfl_0
    LD r1, r1, CR_LFN
    RET
cfl_0:
    LI r1, 0
    RET

aj_mas:                         ; tk70: (mi_da) termina el renglon ; si se midio con error, cuanto puede errar (sector 64)
    LD r1, r0, AJ_T
    JZ r1, putnl
    PUSH lr
    LI r1, 1
    LI r2, 64
    LI r3, 0xC700
    LI r4, 1
    CALL mi_disco
    JMP aj_dice
.tope 0x6000


.equ CF_SEC,   70               ; (en el disco: sectores que no usa nadie, entre los del programa)
.equ CF_SEN,   3                ; las sencillas, al principio de CF_FAB
.org 0x5900
; ===== tk67: aprender la forma, no solo los numeros =====
; Una FORMA son los pasos de una regla de columnas (que clase, que columnas) con los numeros libres.  Las aprendidas (LB_*) van primero ; despues
; las de fabrica (CF_FAB): las que este mismo sistema aprendio al entrenarlo.  Con pocos ejemplos se prueba cada forma, con cada manera de elegir
; columnas: con sus numeros (nivel 0), con uno distinto de los comunes (1), con uno cualquiera (2), con dos (3).  La suma final sale de la cuenta.
cf_buscar:                      ; (tk_buscar, antes que lo demas, si pregunta el) una forma conocida, con otros numeros? -> r1 = 0 si hay (instalada)
    PUSH lr
    LD r1, r0, PQ_ON
    LD r2, r0, PQ_MU
    SLT r2, r1                  ; (pregunta el, y no es la segunda opinion)
    JZ r2, sal_1
    LD r1, r0, CF_HA            ; (si la regla que fallo era de aca, no se insiste con ese metodo)
    JZ r1, cfb_1
    ST r0, r0, RE_ON
    ST r0, r0, CF_HA
cfb_1:
    CALL cr_ini
    ST r0, r0, CR_ARB
    ST r0, r0, CR_ET
    LI r1, 1
    ST r1, r0, CF_ON
    LIW r1, CF_PAS
    CALL cr_limite
    LI r1, 0
cfb_n:                          ; cada nivel
    ST r1, r0, CF_NV
    LI r1, CF_FAB
    ST r1, r0, CF_F
    ST r0, r0, CR_IX
cfb_f:                          ; cada forma
    CALL cf_abre
    JZ r1, cfb_0
    SEQI r1, 2
    JNZ r1, cfb_s
    JMP cfb_c
cfb_0:
    ST r0, r0, CF_M
cfb_m:                          ; cada manera de elegir las columnas
    LD r8, r0, CF_M
    LD r4, r0, CP_NI
    LD r2, r0, CP_N0
    CALL cpm_e                  ; -> CP_MP ; r1 = 0 si son distintas ; r8 = 0 si no se paso
    JNZ r1, cfb_x
    JNZ r8, cfb_c
    CALL cf_numeros
    JNZ r1, cfb_s
cfb_x:
    LD r1, r0, CF_M
    ADDI r1, 1
    ST r1, r0, CF_M
    JMP cfb_m
cfb_c:
    LD r1, r0, CR_IX
    ADDI r1, 1
    ST r1, r0, CR_IX
    JMP cfb_f
cfb_s:                          ; fin del nivel, o del tiempo
    LD r1, r0, CR_HAY
    JNZ r1, cfb_h
    CALL cf_tiempo
    JZ r1, cfb_z
    LD r1, r0, CF_NV
    ADDI r1, 1
    MOV r2, r1
    SLTI r2, 4
    JNZ r2, cfb_n
cfb_z:
    ST r0, r0, CF_ON
    JMP sal_1
cfb_h:
    ST r0, r0, CF_ON
    LD r1, r0, CR_SX            ; (la forma de la mejor) una suma o un producto: esas las encuentra lo de siempre
    ST r0, r0, CR_SX
    LD r2, r0, LB_N
    SUB r1, r2
    JZ r1, cfb_l
    SLTI r1, CF_SEN
    JNZ r1, sal_1
    LD r1, r0, CR_BE
    SHRI r1, 12
    SEQI r1, 1
    JZ r1, cfb_i
cfb_l:                          ; una suma de 2 o 3 entradas, con algun signo menos: esa si (lo de siempre puede decir "3a - 2b" como "(3a + 61b) mod 63")
    LD r1, r0, CR_NI
    SLTI r1, 2
    JNZ r1, sal_1
    LD r2, r0, CR_BE+1
    ANDI r2, 1023
cfb_k:
    LD r3, r2, CR_BE+1
    OR r1, r3
    ADDI r2, -1
    JNZ r2, cfb_k
    SHRI r1, 27
    ANDI r1, 1
    JZ r1, sal_1
cfb_i:
    CALL cr_pone
    JNZ r1, sal_1
    LI r1, 16
    ST r1, r0, TK_MET
    ST r1, r0, CF_HA
    LD r1, r0, CR_PM
    ST r1, r0, CF_PU
    LI r1, str_cf1
    CALL puts
    JMP sal_0

cf_abre:                        ; la forma CR_IX: CF_ST pasos, CF_N cuantos, CP_NI entradas, CF_MA columnas de la suma (bits) y sus numeros
    PUSH lr                     ;    -> r1 = 0 ; 1: aca no sirve ; 2: no hay mas
    LD r1, r0, CR_NI
    ST r1, r0, CP_N0
    LD r7, r0, CR_IX
    LD r2, r0, LB_N
    MOV r1, r7
    SLT r1, r2
    JZ r1, cfa_f
    LD r3, r7, LB_P             ; una regla aprendida: sus pasos, sin la suma final
    LD r4, r7, LB_F             ; r4 = los multiplicadores, con su columna
    LD r6, r3, 0
    MOV r5, r6
    SHRI r5, 8
    ANDI r5, 15
    SHRI r6, 12
    ADDI r6, -1
    ADDI r3, 1
    MOV r1, r4
    SUB r1, r3
    SUB r1, r6
    SEQI r1, 1
    JZ r1, sal_1                ; (con una suma en el medio, no)
    MOV r1, r6
    SLTI r1, 8
    JZ r1, sal_1                ; (ni con mas de 7 pasos: no entran en el recorrido)
    LD r8, r4, -1
    ANDI r8, 1023
    LI r2, 0
cfa_m:
    LD r1, r4, 0
    SHRI r1, 28
    LI r7, 1
    SHL r7, r1
    OR r2, r7
    ADDI r4, 1
    ADDI r8, -1
    JNZ r8, cfa_m
    JMP cfa_g
cfa_f:                          ; de fabrica: [pasos << 20 | entradas << 16 | columnas de la suma], pasos
    LD r3, r0, CF_F
    LD r2, r3, 0
    LI r1, 2
    JZ r2, sal_x
    ADDI r3, 1
    MOV r5, r2
    SHRI r5, 16
    ANDI r5, 3
    MOV r6, r2
    SHRI r6, 20
    MOV r1, r3
    ADD r1, r6
    ST r1, r0, CF_F
    ANDI r2, 0xFFFF
cfa_g:
    ST r2, r0, CF_MA
    ST r3, r0, CF_ST
    ST r5, r0, CP_NI
    ST r6, r0, CF_N
    LD r1, r0, CP_N0
    SLT r1, r5                  ; (necesita mas entradas)
    JNZ r1, sal_x
    ST r0, r0, CF_NP
cfa_n:                          ; sus numeros, sin repetir
    ST r1, r0, CF_L
    LD r2, r0, CF_N
    SUB r2, r1
    JZ r2, sal_0
    CALL cf_dec
    LD r1, r0, CF_L
    ADDI r1, 1
    JMP cfa_n

cf_numeros:                     ; la forma, con esas columnas y los numeros del nivel CF_NV -> r1 = 1 si se acabo el tiempo
    PUSH lr
    ST r0, r0, CF_L0
    LD r1, r0, CF_NV
    JNZ r1, cfn_0
    CALL cf_una
    JMP cfn_t
cfn_0:
    ST r0, r0, CF_P
cfn_p:                          ; cada uno de sus numeros
    ST r0, r0, CF_L0
    LI r1, 99
    ST r1, r0, CF_FI
    LD r7, r0, CF_P
    LD r1, r0, CF_NP
    SUB r1, r7
    JZ r1, sal_0
    ST r0, r0, CF_X
cfn_x:
    LD r1, r0, CF_X
    CALL cf_lista
    JZ r1, cfn_q
    LD r7, r0, CF_P
    ST r1, r7, CF_W
    LD r1, r0, CF_NV
    SEQI r1, 3
    JNZ r1, cfn_2
    CALL cf_una
    LD r2, r0, CF_FI            ; r2 = el paso donde entra ese numero (si no llego, falla sin el: otro)
    MOV r3, r2
    SLTI r3, 16
    JZ r3, cfn_q
    ST r2, r0, CF_L0
    LD r3, r0, CF_NV
    ADDI r3, -2
    JNZ r3, cfn_y
    JNZ r1, cfn_q               ; (nivel 2: van subiendo ; si ya es mayor que lo que parte, los que siguen tampoco)
    LD r3, r0, CF_ST
    ADD r3, r2
    LD r3, r3, 0
    SHRI r3, 28
    SEQI r3, KR                 ; (los de un cambio de base, solo los comunes)
    JNZ r3, cfn_q
    JMP cfn_y
cfn_2:                          ; y otro mas
    LD r1, r0, CF_P
cfn_3:
    ADDI r1, 1
    ST r1, r0, CF_Q
    LD r2, r0, CF_NP
    SUB r2, r1
    JZ r2, cfn_y
    ST r0, r0, CF_Y
cfn_4:
    LD r1, r0, CF_Y
    CALL cf_lista
    JZ r1, cfn_5
    LD r7, r0, CF_Q
    ST r1, r7, CF_W
    CALL cf_una
    LD r1, r0, CF_Y
    ADDI r1, 1
    ST r1, r0, CF_Y
    JMP cfn_4
cfn_5:
    LD r1, r0, CF_Q             ; (vuelve al suyo)
    LD r2, r1, CF_V
    ST r2, r1, CF_W
    JMP cfn_3
cfn_y:
    CALL cf_tiempo
    JZ r1, sal_1
    LD r1, r0, CF_X
    ADDI r1, 1
    ST r1, r0, CF_X
    JMP cfn_x
cfn_q:
    LD r7, r0, CF_P
    LD r1, r7, CF_V
    ST r1, r7, CF_W
    ADDI r7, 1
    ST r7, r0, CF_P
    JMP cfn_p
cfn_t:
    CALL cf_tiempo
    XORI r1, 1
    POP lr
    RET


; ===== tk68: misiones grandes hechas de misiones chicas =====
; (lo que esta siempre) trae del disco la parte que hace falta: de 0x8600 a 0xDFFF son las tablas de las busquedas, y fuera de una busqueda no las usa nadie
mg_preg:                        ; (tk_pq)
    PUSH lr
    CALL mg_trae
    POP lr
    JMP ov_preg
mg_trae:
    LI r1, 1
    LI r2, MG_SEC
    LI r3, 0x9000
    LI r4, MG_NS
    JMP mi_disco
mg_pide:                        ; (tk_pr) corrigiendo una parte de una grande: cuando ya sale, no pide mas entradas: la guarda, y vuelve a la grande
    ST r0, r0, MG_NU
    LD r1, r0, RB_ON            ; (tk69: el robot no necesita que le pidan)
    JNZ r1, pqa_x
    LD r1, r0, MG_VU
    JZ r1, mi_pide
    JMP mi_fin
mg_fin:                         ; (tk_eof)
    CALL mg_trae
    JMP ov_fin

.tope 0x5A00

.org 0x8000, 0x4600
CF_FAB:                         ; [pasos << 20 | entradas << 16 | columnas de la suma], pasos ; termina en 0
    .word 0x00010001    ; 1:F(a)
    .word 0x00120004, 0x20100C00    ; 2:Jab3 F(c)
    .word 0x00120007, 0x20100C00    ; 2:Jab3 F(abc)
    .word 0x00110006, 0x00000007    ; 1:Sa F(bc)
    .word 0x00110002, 0x0000741E    ; 1:Sa^ F(b)
    .word 0x00230018, 0x20100C00, 0x20200C00    ; 3:Jab3 Jac3 F(de)
    .word 0x0021000C, 0x8000F064, 0x0100003C    ; 1:Ra Sb F(cd) #011
    .word 0x00220018, 0x20100C00, 0x0200000A    ; 2:Jab3 Sc F(de)
    .word 0x00110002, 0x0000000C    ; 1:Sa F(b)
    .word 0x00110002, 0x00003019    ; 1:Sa~ F(b)
    .word 0x0022003C, 0x00000064, 0x01000064    ; 2:Sa Sb F(cdef) #00
    .word 0x0021001C, 0x0000003C, 0x0100003C    ; 1:Sa Sb F(cde) #00
    .word 0x00110006, 0x00002009    ; 1:Sa^ F(bc)
    .word 0x00120004, 0x10100400    ; 2:Dab1 F(c)
    .word 0x00120004, 0x40101000    ; 2:Xab4 F(c)
    .word 0x00220018, 0x20100000, 0x02000007    ; 2:Jab0 Sc F(de)
    .word 0x00220018, 0x0000000C, 0x21200C00    ; 2:Sa Jbc3 F(de)
    .word 0x0021001A, 0x00000018, 0x02000006    ; 1:Sa Sc F(bde)
    .word 0x00120004, 0x10100000    ; 2:Dab0 F(c)
    .word 0x00220008, 0x20100C00, 0x02018C64    ; 2:Jab3 Sc^ F(d)
    .word 0x00320030, 0x8000F064, 0x21200000, 0x0300003C    ; 2:Ra Jbc0 Sd F(ef) #011
    .word 0x00110002, 0x20000C00    ; 1:Jaa3 F(b)
    .word 0x00210004, 0x90000002, 0x01001C08    ; 1:Laa Sb^ F(c)
    .word 0x00210004, 0x90000002, 0x0100000A    ; 1:Laa Sb F(c)
    .word 0x00320020, 0x90000002, 0x02001C08, 0x31300C00    ; 2:Laa Sc^ Mbd F(e)
    .word 0x00320020, 0x90000002, 0x0200000A, 0x31300C00    ; 2:Laa Sc Mbd F(e)
    .word 0x00330060, 0x20100C00, 0x22300000, 0x04000014    ; 3:Jab3 Jcd0 Se F(fg)
    .word 0x00220009, 0x20100C00, 0x02000064    ; 2:Jab3 Sc F(ad)
    .word 0x00230020, 0x10100400, 0x22300C00    ; 3:Dab1 Jcd3 F(f)
    .word 0x00220018, 0x20100400, 0x02000007    ; 2:Jab1 Sc F(de)
    .word 0x00320070, 0x20100C00, 0x0200003C, 0x0300003C    ; 2:Jab3 Sc Sd F(efg) #00
    .word 0x00330060, 0x20100000, 0x22300000, 0x0400003C    ; 3:Jab0 Jcd0 Se F(fg)
    .word 0x00110003, 0x20000C00    ; 1:Jaa3 F(ab)
    .word 0x0021001C, 0x00000005, 0x01000004    ; 1:Sa Sb F(cde)
    .word 0x00220008, 0x20100000, 0x02002C0C    ; 2:Jab0 Sc^ F(d)
    .word 0x0021001A, 0x0000C864, 0x02000032    ; 1:Sa~ Sc F(bde)
    .word 0x00120005, 0x20100C00    ; 2:Jab3 F(ac)
    .word 0x00110004, 0x00000009    ; 1:Sa F(c)
    .word 0x00120007, 0x40101000    ; 2:Xab4 F(abc)
    .word 0x0021000C, 0x8000F064, 0x0100001E    ; 1:Ra Sb F(cd)
    .word 0x00210014, 0x00000064, 0x0100000C    ; 1:Sa Sb F(ce)
    .word 0x00310020, 0x0000000A, 0x0100000A, 0x22300C00    ; 1:Sa Sb Jcd3 F(f) #00
    .word 0x00320070, 0x20100000, 0x0200000A, 0x0300000A    ; 2:Jab0 Sc Sd F(efg) #00
    .word 0x0022000C, 0x20100C00, 0x00006019    ; 2:Jab3 Sa^ F(cd)
    .word 0x00420060, 0x8000F064, 0x8100F064, 0x22300000, 0x0400003C    ; 2:Ra Rb Jcd0 Se F(fg) #01011
    .word 0x00220010, 0x0000A82B, 0x21200C00    ; 2:Sa^ Jbc3 F(e)
    .word 0x00220018, 0x40101400, 0x0200000C    ; 2:Xab5 Sc F(de)
    .word 0x00330070, 0x20100000, 0x03000008, 0x22400C00    ; 3:Jab0 Sd Jce3 F(efg)
    .word 0x00330048, 0x20100C00, 0x22200C00, 0x04000803    ; 3:Jab3 Jcc3 Se^ F(dg)
    .word 0x004300C0, 0x8000F064, 0x21200C00, 0x23400000, 0x0500003C    ; 3:Ra Jbc3 Jde0 Sf F(gh) #011
    .word 0x00330060, 0x0000000C, 0x21300C00, 0x22400C00    ; 3:Sa Jbd3 Jce3 F(fg)
    .word 0x00330060, 0x00001807, 0x20100C00, 0x22300C00    ; 3:Sa^ Jab3 Jcd3 F(fg)
    .word 0x00310074, 0x0000000A, 0x0100000A, 0x0300000A    ; 1:Sa Sb Sd F(cefg) #000
    .word 0x00110006, 0x0000180C    ; 1:Sa~ F(bc)
    .word 0x00120004, 0x40101400    ; 2:Xab5 F(c)
    .word 0x00110004, 0x00002C0C    ; 1:Sa^ F(c)
    .word 0x00120008, 0x10100000    ; 2:Dab0 F(d)
    .word 0x00220008, 0x20100000, 0x02000402    ; 2:Jab0 Sc~ F(d)
    .word 0x00220008, 0x20100C00, 0x02000002    ; 2:Jab3 Sc F(d)
    .word 0x00230010, 0x20100C00, 0x13200000    ; 3:Jab3 Ddc0 F(e)
    .word 0x00330020, 0x20100C00, 0x22300000, 0x0400CC34    ; 3:Jab3 Jcd0 Se^ F(f)
    .word 0x00230010, 0x20100C00, 0x22300C00    ; 3:Jab3 Jcd3 F(e)
    .word 0x00330028, 0x20100C00, 0x22300C00, 0x04000064    ; 3:Jab3 Jcd3 Se F(df)
    .word 0x00330020, 0x20100C00, 0x22300C00, 0x040003E8    ; 3:Jab3 Jcd3 Se F(f)
    .word 0x00330020, 0x90100002, 0x22300C00, 0x04000002    ; 3:Lab Jcd3 Se F(f) #00
    .word 0x0021000C, 0x8000F064, 0x0100783C    ; 1:Ra Sb~ F(cd) #011
    .word 0x0021000E, 0x00000002, 0x20200C00    ; 1:Sa Jac3 F(bcd)
    .word 0x00310018, 0x0000000A, 0x21100C00, 0x22200C00    ; 1:Sa Jbb3 Jcc3 F(de)
    .word 0x00210008, 0x00000064, 0x21200C00    ; 1:Sa Jbc3 F(d)
    .word 0x00310030, 0x00000064, 0x21200C00, 0x0300000C    ; 1:Sa Jbc3 Sd F(ef)
    .word 0x0021000E, 0x0000000A, 0x22200C00    ; 1:Sa Jcc3 F(bcd)
    .word 0x0021000A, 0x0000000A, 0x22200C00    ; 1:Sa Jcc3 F(bd)
    .word 0x0021000C, 0x0000000A, 0x0100000A    ; 1:Sa Sb F(cd) #00
    .word 0x00210018, 0x0000000C, 0x01000004    ; 1:Sa Sb F(de)
    .word 0x00410040, 0x0000000A, 0x0100000A, 0x22300C00, 0x24500C00    ; 1:Sa Sb Jcd3 Jef3 F(g) #00
    .word 0x00310078, 0x00000005, 0x01000002, 0x02000002    ; 1:Sa Sb Sc F(defg) #011
    .word 0x00310030, 0x0000000A, 0x0100000A, 0x0300000A    ; 1:Sa Sb Sd F(ef) #000
    .word 0x0021001A, 0x00000803, 0x02000002    ; 1:Sa^ Sc F(bde)
    .word 0x00110003, 0x50000006    ; 1:Za F(ab)
    .word 0x00120005, 0x10100000    ; 2:Dab0 F(ac)
    .word 0x0012000D, 0x10100000    ; 2:Dab0 F(acd)
    .word 0x00320070, 0x20100400, 0x0200000A, 0x03000005    ; 2:Jab1 Sc Sd F(efg)
    .word 0x00320068, 0x20100400, 0x02000032, 0x04000014    ; 2:Jab1 Sc Se F(dfg)
    .word 0x00220008, 0x20100400, 0x02018C64    ; 2:Jab1 Sc^ F(d)
    .word 0x00320068, 0x20100C00, 0x02000032, 0x04000014    ; 2:Jab3 Sc Se F(dfg)
    .word 0x00220018, 0x90100010, 0x0200000A    ; 2:Lab Sc F(de)
    .word 0x00220018, 0x9010003C, 0x0200003C    ; 2:Lab Sc F(de) #00
    .word 0x00220008, 0x9010000C, 0x0200741E    ; 2:Lab Sc^ F(d)
    .word 0x00320030, 0x8000F064, 0x21200800, 0x0300003C    ; 2:Ra Jbc2 Sd F(ef) #011
    .word 0x00320010, 0x8000F064, 0x21200C00, 0x0300003C    ; 2:Ra Jbc3 Sd F(e) #011
    .word 0x00320030, 0x80000C04, 0x21200C00, 0x03000003    ; 2:Ra Jbc3 Sd F(ef) #011
    .word 0x00420060, 0x8000F064, 0x8100F064, 0x22300800, 0x0400003C    ; 2:Ra Rb Jcd2 Se F(fg) #01011
    .word 0x00320030, 0x00000003, 0x20100C00, 0x21200C00    ; 2:Sa Jab3 Jbc3 F(ef)
    .word 0x0022001C, 0x0000000A, 0x21200C00    ; 2:Sa Jbc3 F(cde)
    .word 0x00320030, 0x00000004, 0x21200C00, 0x21300C00    ; 2:Sa Jbc3 Jbd3 F(ef)
    .word 0x00320022, 0x00000064, 0x21300C00, 0x22300C00    ; 2:Sa Jbd3 Jcd3 F(bf)
    .word 0x0032001C, 0x0000000A, 0x21300C00, 0x22300C00    ; 2:Sa Jbd3 Jcd3 F(cde)
    .word 0x0022001C, 0x00000011, 0x01000017    ; 2:Sa Sb F(cde)
    .word 0x00220028, 0x0000000A, 0x0100000A    ; 2:Sa Sb F(df) #00
    .word 0x00320040, 0x0000000A, 0x0100000A, 0x43501000    ; 2:Sa Sb Xdf4 F(g) #00
    .word 0x00320040, 0x00001406, 0x02001406, 0x21400C00    ; 2:Sa^ Sc^ Jbe3 F(g) #00
    .word 0x00330060, 0x10100000, 0x20200C00, 0x22300C00    ; 3:Dab0 Jac3 Jcd3 F(fg)
    .word 0x00330020, 0x20100000, 0x22300000, 0x04000003    ; 3:Jab0 Jcd0 Se F(f)
    .word 0x00330060, 0x20100000, 0x22300C00, 0x0400000C    ; 3:Jab0 Jcd3 Se F(fg)
    .word 0x00230030, 0x20100400, 0x13200000    ; 3:Jab1 Ddc0 F(ef)
    .word 0x00230010, 0x20100C00, 0x13200400    ; 3:Jab3 Ddc1 F(e)
    .word 0x00330060, 0x20100C00, 0x22300400, 0x0400000A    ; 3:Jab3 Jcd1 Se F(fg)
    .word 0x004301C0, 0x20100C00, 0x22300C00, 0x0400000C, 0x0500000C    ; 3:Jab3 Jcd3 Se Sf F(ghi) #00
    .word 0x00330020, 0x20100C00, 0x7300000A, 0x22400C00    ; 3:Jab3 Nd Jce3 F(f)
    .word 0x004300C0, 0x8000F064, 0x21200000, 0x23400000, 0x0500003C    ; 3:Ra Jbc0 Jde0 Sf F(gh) #011
    .word 0x004300C0, 0x8000F064, 0x21200000, 0x23400400, 0x0500003C    ; 3:Ra Jbc0 Jde1 Sf F(gh) #011
    .word 0x004300C0, 0x8000F064, 0x8100F064, 0x23400800, 0x15200000    ; 3:Ra Rb Jde2 Dfc0 F(gh) #0101
    .word 0x00430040, 0x8000F064, 0x8100F064, 0x23400800, 0x22500C00    ; 3:Ra Rb Jde2 Jcf3 F(g) #0101
    .word 0x003301F8, 0x00000064, 0x01000064, 0x02000064    ; 3:Sa Sb Sc F(defghi) #000
    .word 0x00330150, 0x0000000A, 0x0100000A, 0x0200000A    ; 3:Sa Sb Sc F(egi) #000
    .word 0x00310024, 0x00000006, 0x12000400, 0x21300C00    ; 1:Sa Dca1 Jbd3 F(cf)
    .word 0x00310036, 0x00000004, 0x22200C00, 0x03000007    ; 1:Sa Jcc3 Sd F(bcef)
    .word 0x00310078, 0x00000019, 0x00000018, 0x01000019    ; 1:Sa Sa Sb F(defg) #010
    .word 0x0021001A, 0x00000019, 0x02003018    ; 1:Sa Sc~ F(bde)
    .word 0x00210008, 0x0000EC3C, 0x71000003    ; 1:Sa^ Nb F(d)
    .word 0x00110002, 0x50000005    ; 1:Za F(b)
    .word 0x0012000A, 0x10100400    ; 2:Dab1 F(bd)
    .word 0x00120008, 0x10100400    ; 2:Dab1 F(d)
    .word 0x00220010, 0x20100000, 0x02000005    ; 2:Jab0 Sc F(e)
    .word 0x00320048, 0x20100000, 0x020F9FE8, 0x04002009    ; 2:Jab0 Sc^ Se^ F(dg)
    .word 0x00520074, 0x20100C00, 0x50000003, 0x20300C00, 0x21300C00, 0x22300C00    ; 2:Jab3 Za Jad3 Jbd3 Jcd3 F(cefg)
    .word 0x00320010, 0x80000803, 0x21200400, 0x13000000    ; 2:Ra Jbc1 Dda0 F(e)
    .word 0x00420041, 0x8001900A, 0x8101900A, 0x22300C00, 0x04000064    ; 2:Ra Rb Jcd3 Se F(ag) #01011
    .word 0x0032004C, 0x0000000A, 0x0100000A, 0x23500C00    ; 2:Sa Sb Jdf3 F(cdg) #00
    .word 0x00220010, 0x00000402, 0x21200C00    ; 2:Sa~ Jbc3 F(e)
    .word 0x0032000A, 0x50000402, 0x21200C00, 0x20200C00    ; 2:Za Jbc3 Jac3 F(bd)
    .word 0x00330020, 0x20100000, 0x22300000, 0x04000803    ; 3:Jab0 Jcd0 Se^ F(f)
    .word 0x004300C0, 0x8000F064, 0x21300800, 0x22400800, 0x0500003C    ; 3:Ra Jbd2 Jce2 Sf F(gh) #011
    .word 0x00330062, 0x00000002, 0x21400C00, 0x22400C00    ; 3:Sa Jbe3 Jce3 F(bfg)
    .word 0x00430034, 0x50000002, 0x21300C00, 0x22300C00, 0x20300C00    ; 3:Za Jbd3 Jcd3 Jad3 F(cef)
    .word 0

; ---- tk70: medir con error -------------------------------------------------
.equ AJ_T,     MGEN+84          ; cuanto erran los ejemplos (0 = son justos) ; viaja con la mision: el final de MGEN no lo usa nadie
.equ AJ_P,     MGEN+85          ; 1 = y ademas crece con la medida (T * y / 128)
.equ AJ_NO,    MGEN+86          ; 1 = ya dijo que son justos
.equ AJ_SX,    MGEN+87          ; (sus entradas) el que parecia mal medido, y no estaba
.equ AJ_SY,    MGEN+88
.equ AJ_TM,    5
aj_buscar:                      ; (tk_res, pq_busca) tk_buscar ; si nada da justo, o si ya se sabe que los ejemplos erran, el ajuste
    PUSH lr
    LD r1, r0, AJ_T
    JNZ r1, ajq_1
    CALL tk_buscar
    JZ r1, sal_x
    LD r1, r0, AJ_NO
    JNZ r1, sal_x
ajq_1:
    LD r1, r0, MI_US            ; (corrigiendo una que ya sabia, primero se pregunta si lo de antes sigue igual: ov_cambio)
    LD r2, r0, MG_NU
    SEQI r2, 0
    AND r1, r2
    JNZ r1, sal_x
    CALL aj_trae                ; 0: los ejemplos quedaron limpios, y falta buscar ; si ya quedo la regla, no vuelve aca
    JNZ r1, sal_x
    CALL tk_buscar
    POP lr
    RET
aj_trae:
    PUSH lr
    LI r1, 1                    ; (sectores 92 a 94)
    LI r2, 92
    LI r3, 0xC400
    LI r4, 3
    CALL mi_disco
    JMP aj_ajusta
aj_dif:                         ; r1 = lo que midio, r2 = lo que da la regla -> r1 = 0 si es lo mismo (con error, a 2T + 1 o menos) ; usa r2, r4, r6
    LI r4, 1
aj_dif0:                        ; (con r4 = 0, a T o menos: para saber si algo cambio)
    SUB r1, r2
    JZ r1, ajd_x
    LD r6, r0, AJ_P
    MUL r6, r2
    LD r2, r0, AJ_T
    JZ r2, ajd_x
    MUL r6, r2
    SHRI r6, 7
    ADD r2, r6
    JZ r4, ajd_1
    ADD r2, r2
    ADDI r2, 1
ajd_1:
    ADD r1, r2
    ADD r2, r2
    SLT r2, r1
    MOV r1, r2
ajd_x:
    RET
aj_viejo:                       ; (ov_cambio) midiendo con error, los de antes son todos menos el que acaba de agregar: r1 = 1 ; si no, r4 = cuantos hay guardados, para comparar
    LD r1, r0, AJ_T
    JZ r1, ajw_1
    LD r1, r0, MG_NK
    LD r4, r0, TK_NT
    SUB r1, r4
    ADDI r1, -1
    SUB r1, r7
    LI r4, 0
    RET
ajw_1:
    LD r4, r0, MI_N
    SHLI r4, 4
    LD r4, r4, MI_DIR+8
    RET
.tope 0x8200

.org 0xF000, 0x4800
cf_una:                         ; la forma con los numeros CF_W: hace las columnas, y mira si la salida es su suma ; si vale, cr_anota -> r1 = 1: con uno mayor, tampoco
    PUSH lr
    LD r1, r0, CF_L0            ; (los pasos de antes de donde entra el numero que cambia ya estan hechos)
    LD r2, r1, CR_LN
    LD r3, r1, CR_LF
    JNZ r1, cfu_0
    LD r2, r0, CR_NI
    LI r3, 0
cfu_0:
    ST r2, r0, CR_NC
    ST r3, r0, CR_FL
cfu_l:
    ST r1, r0, CF_L
    LD r2, r0, CF_N
    ST r2, r0, CR_LEN
    SUB r2, r1
    JZ r2, cfu_f
    CALL cf_dec
    JNZ r1, sal_0               ; (el corrimiento no llega a k ; tk68: con un k mayor, puede ser)
    LD r7, r0, CF_L             ; (queda escrito como un nivel del recorrido: lo que sigue es lo de siempre)
    LD r1, r0, CS_KD
    SEQI r1, KR                 ; (un cambio de base de algo que siempre es menor no hace nada: sobra)
    JZ r1, cfu_1
    CALL cfu_c
    JNZ r1, sal_x
cfu_1:
    LD r1, r0, CS_KD
    LI r2, CF_CJ
    SHR r2, r1
    ANDI r2, 1
    SHLI r2, 12
    OR r1, r2
    ST r1, r7, CR_GN
    LD r1, r0, CS_I
    ST r1, r7, CR_PI
    LD r1, r0, CS_J
    ST r1, r7, CR_PJ
    LD r1, r0, CS_K
    ST r1, r7, CR_TK
    LD r1, r0, CS_C
    ST r1, r7, CR_TC
    LD r1, r0, CR_NC
    ST r1, r7, CR_LN
    LD r1, r0, CR_FL
    ST r1, r7, CR_LF
    CALL cr_paso
    JNZ r1, cfu_n
    LD r1, r0, CF_L
    ADDI r1, 1
    JMP cfu_l
cfu_n:
    LD r1, r0, CS_KD            ; partir en mas de lo que hay?
    JNZ r1, sal_0
    CALL cfu_c
    JMP sal_x
cfu_f:
    CALL cr_criba
    JMP sal_0

cfu_c:                          ; -> r1 = 1 si el numero es mayor que todo lo que hay en la columna
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    LD r2, r0, CS_K
    SLT r1, r2
    RET

cf_junta:                       ; (cr_junta) con una forma: las columnas de su suma, y las entradas que no usa ; de la ultima a la primera -> r3 = cuantas ; r1 = 0 si no son mas de 7
    LI r3, 0
    LD r6, r0, CR_NC
cfj_l:
    ADDI r6, -1                 ; r6 = columna ; r4 = cual es en la forma
    LD r4, r0, CP_NI
cfj_e:
    ADDI r4, -1
    LD r1, r4, CP_MP
    SUB r1, r6
    JZ r1, cfj_m
    JNZ r4, cfj_e
    MOV r4, r6
    LD r1, r0, CP_N0
    SLT r4, r1
    JNZ r4, cfj_s               ; (una entrada que la forma no usa)
    MOV r4, r6
    SUB r4, r1
    LD r1, r0, CP_NI
    ADD r4, r1
cfj_m:
    LD r1, r0, CF_MA
    SHR r1, r4
    ANDI r1, 1
    JZ r1, cfj_n
cfj_s:
    MOV r1, r6
    MULI r1, 48
    ADDI r1, CR_V
    ST r1, r3, CR_PT
    ST r6, r3, CR_ID
    ADDI r3, 1
cfj_n:
    JNZ r6, cfj_l
    MOV r1, r3                  ; (como cr_junta: hasta 7 ; CR_PT y CR_ID tienen 8 lugares, y el ultimo es para la salida)
    SHRI r1, 3
    RET

cf_punt:                        ; (cr_punt) con una forma: cuesta decir cual, que columnas, y los numeros que cambian (1 cada uno que no) ; la suma, como siempre
    LD r9, r0, CR_FL            ; r9 = columnas que se usan: en otro paso, o en la suma
    SHRI r9, 16
    LD r6, r0, CR_M
cfp_u:
    ADDI r6, -1
    LD r2, r6, CR_ID
    LI r1, 1
    SHL r1, r2
    OR r9, r1
    JNZ r6, cfp_u
    LD r7, r0, CF_N
cfp_a:                          ; cada paso que parte
    JZ r7, cfp_i
    ADDI r7, -1
    LD r1, r7, CR_GN
    JNZ r1, cfp_a
    LD r5, r7, CR_LN            ; r5 = la columna de su cociente
    LD r1, r7, CR_TC
    JNZ r1, cfp_v
    MOV r8, r7                  ; partir lo ya partido, sin usar ningun resto, es partir una vez sola (y en un numero cualquiera): no vale
cfp_q:
    JZ r8, cfp_v
    ADDI r8, -1
    LD r1, r8, CR_GN
    LD r2, r8, CR_TC
    OR r1, r2
    JNZ r1, cfp_q
    LD r2, r8, CR_LN
    LD r1, r7, CR_PI
    SUB r1, r2
    JNZ r1, cfp_q
    MOV r1, r9
    SHR r1, r2
    MOV r2, r9
    SHR r2, r5
    OR r1, r2
    ANDI r1, 2
    JZ r1, sal_1
cfp_v:                          ; con otro numero: si el cociente da solo dos valores, puede ser un corte y no algo que se repite: que pregunte mas
    LD r1, r0, CF_NV
    JZ r1, cfp_a
    MULI r5, 48
    LD r3, r5, CR_V             ; r3, r4 = los dos primeros distintos
    MOV r4, r3
    LD r6, r0, CR_K
    ADD r6, r5
cfp_w:
    ADDI r6, -1
    LD r1, r6, CR_V
    MOV r2, r1
    SUB r2, r3
    JZ r2, cfp_x
    MOV r2, r1
    SUB r2, r4
    JZ r2, cfp_x
    MOV r2, r3
    SUB r2, r4
    JNZ r2, cfp_a               ; tres: bien
    MOV r4, r1
cfp_x:
    MOV r1, r6
    SUB r1, r5
    JNZ r1, cfp_w
    JMP sal_1
cfp_i:
    ST r0, r0, CR_NVI
    LD r1, r0, CR_IX
    CALL cr_bits
    ST r1, r0, CR_PP
    LD r1, r0, CF_M
    CALL cr_bits
    CALL cpu_mas
    LD r7, r0, CF_NP
cfp_l:
    JZ r7, cfp_s
    ADDI r7, -1
    LD r1, r7, CF_W
    CALL cr_num
    LD r2, r7, CF_W
    LD r3, r7, CF_V
    SUB r2, r3
    JNZ r2, cfp_c
    LI r1, 1
cfp_c:
    CALL cpu_mas
    JMP cfp_l

cfp_s:                          ; una sola columna: lo que se separan las salidas ya dice el multiplicador (CR_GD), y la constante es correrla
    LD r1, r0, CR_M
    SEQI r1, 1
    JZ r1, cpu_f
    LD r1, r0, CR_PP
    ST r1, r0, CR_PS
    LD r1, r0, CR_MU
    CALL cr_abs
    LD r3, r0, CR_GD
    MOV r2, r3
    MOD r2, r1
    JNZ r2, cpu_f
    DIV r3, r1
    MOV r1, r3
    ADDI r1, -1
    CALL cr_bits
    ADDI r1, 4
    CALL cpu_mas
    JMP cpu_e

cf_umbral:                      ; (pq_bien) con cuanto alcanza con 3 aciertos: lo que cuesta la regla mas 10 bits (en cuartos) -> r6 ; r1 = 1 si vale para esta
    LD r1, r0, CF_HA
    JZ r1, cfv_1
    LD r1, r0, TK_MET
    SEQI r1, 16
    LD r6, r0, CF_PU
    SHLI r6, 2
    ADDI r6, 40
    RET
cfv_1:
    LD r1, r0, TK_MET           ; (tk65: una cadena sencilla de la voraz, a 8 bits por modulo)
    SEQI r1, 1
    LI r5, NSLOT
    LI r6, 40
cfv_2:
    ADDI r5, -1
    LD r2, r5, P_EST
    SEQI r2, 0
    XORI r2, 1
    SHLI r2, 5
    ADD r6, r2
    JNZ r5, cfv_2
    RET
str_cf1:    .str "(ya conozco esa forma: cambian los numeros)\n"
mg_nada:                        ; (tk_nq) no hay regla para todos los ejemplos ; antes de pedir mas (pq_nada): si corregia una que ya sabia, quiza cambio ;
    LI r1, pq_nada              ;    si es algo nuevo, quiza se arma con lo que ya sabe
    JMP mgn_0
mg_nuevo:                       ; (tk_nq) ... y otra vez, con todos los ejemplos, antes de dejarlo pendiente (pr_nuevo)
    LI r1, pr_nuevo
mgn_0:
    PUSH lr
    PUSH r1
    LD r1, r0, MI_DIR           ; (sabe algo con nombre?)
    LD r2, r0, MI_DIR+16
    OR r1, r2
    LD r2, r0, MI_US
    OR r1, r2
    JZ r1, mgn_1
    CALL mg_trae
    CALL ov_duda
mgn_1:
    POP r1
    POP lr
    JR r1

.tope 0xF0EC                    ; (tk68) ahi queda la linea con que sigue

.equ MG_SEC,   73               ; tk68: sectores MG_SEC ... : corren en 0x9000
.equ MG_NS,    14
.equ MG_NK,    0xF0EC           ; (ov_falla) cuantos ejemplos habia ; 1 = ya pregunto si lo de antes cambio
.equ MG_NU,    0xF0ED
.equ MG_VU,    0xF0EE           ; 1 = se corrige una parte de una grande: al terminar, vuelve
.equ MG_CL,    0xF0EF           ; la linea con que sigue al terminar: largo (0 = nada) y las letras, de a 4 (15)
.org 0x9000, 0x4900
; =====================================================================
;  tk68: MISIONES GRANDES HECHAS DE MISIONES CHICAS.  "total = alquiler + luz": la cuenta se guarda escrita, con los nombres.  Cada parte es una mision
;  que ya sabe (o una letra: a, b, c ... son las entradas de la grande), y puede ser otra grande.  Si le falta una, pide que se la ensenen y sigue.
;  Cuando algo esta mal, pregunta parte por parte, corrige la que falla, y vuelve.  Al terminar una cosa pregunta que mas, sin apagar.
;  Esto se trae del disco (sectores MG_SEC ...) cada vez que hace falta: corre en 0x9000, y despues una busqueda lo puede pisar.
; =====================================================================
.equ MR_T,     0x9F00           ; la linea con que sigue despues de empezar de nuevo (60) ; esto no lo borra ov_rein
.equ MR_L,     0x9F3F           ;    su largo (0 = no hay)
.equ MR_P,     0x9F3E           ;    la primera palabra de putn, mientras esta callado
.equ MG_NO,    0xA000           ; el nombre de la grande (5 palabras y un 0)
.equ MC_P,     0xA008           ; (leer la cuenta) por donde va ; donde empieza y termina la palabra
.equ MC_A,     0xA009
.equ MC_B,     0xA00A
.equ MC_MX,    0xA00B           ; entradas (la letra mas alta)
.equ MC_LV,    0xA00C           ; que tan adentro de otras grandes
.equ MC_D,     0xA00D           ; adonde se escribe la cuenta con todo dicho
.equ MC_N,     0xA00E           ; donde va el paso que sigue
.equ MC_SP,    0xA00F           ; la pila, para salir de golpe
.equ MC_R,     0xA010
.equ MG_NI,    0xA011           ; entradas de la grande
.equ MG_IN,    0xA012           ; la mision que esta instalada + 1
.equ MV_I,     0xA013           ; (hacer la cuenta) paso, tope de la pila, entradas de este nivel
.equ MV_S,     0xA014
.equ MV_F,     0xA015
.equ MV_FP,    0xA016
.equ MG_NP,    0xA017           ; partes que se hicieron
.equ MG_V,     0xA018           ; la salida
.equ MG_I,     0xA019
.equ MG_J,     0xA01A
.equ MG_HA,    0xA01B           ; 1 = hay una cuenta hecha (se puede decir "no")
.equ MG_W,     0xA01C
.equ MG_X,     0xA020           ; las entradas (8)
.equ MG_L,     0xA030           ; numeros de la linea (10) y cuantos
.equ MG_LN,    0xA03C
.equ MG_S,     0xA080           ; el texto de cada nivel (5 de 128)
.equ MG_D,     0xA300           ; la cuenta con todo dicho (160)
.equ MG_TK,    0xA3A0           ; los pasos: operacion, dato (80 x 2)
.equ MG_VS,    0xA440           ; pila de la cuenta (40)
.equ MG_FR,    0xA470           ; niveles (6 de 12): el de antes, donde vuelve, entradas (8), la parte
.equ MG_PA,    0xA4C0           ; las partes (12 de 12): mision, entradas, sus valores (8), lo que dio

ov_preg:                        ; (tk_pq) la primera pregunta ; si ya tiene la linea, no pregunta nada
    LD r1, r0, MR_L
    JNZ r1, ovp_1
    ST r0, r0, MG_CL            ; (lo que habia quedado a medias, ya no)
    LI r5, MI_DIR               ; si sabe dos chicas o mas, y ninguna grande: como se juntan
    LI r6, 0                    ; r6 = cuantas ; r7, r8 = las dos primeras
ovp_2:
    LD r1, r5, 0
    JZ r1, ovp_3
    LD r1, r5, 7
    SHRI r1, 8
    JNZ r1, mi_pregunta
    ADDI r6, 1
    MOV r1, r6
    SEQI r1, 1
    JZ r1, ovp_4
    MOV r7, r5
ovp_4:
    MOV r1, r6
    SEQI r1, 2
    JZ r1, ovp_3
    MOV r9, r5
ovp_3:
    ADDI r5, 16
    MOV r1, r5
    SEQI r1, MI_DIR+256
    JZ r1, ovp_2
    MOV r1, r6
    SLTI r1, 2
    JNZ r1, mi_pregunta
    PUSH lr
    LI r1, str_ov2
    CALL puts
    MOV r1, r7
    ADDI r1, 1
    CALL puts
    LI r1, str_ov3
    CALL puts
    MOV r1, r9
    ADDI r1, 1
    CALL puts
    LI r1, str_ov4
    CALL puts
    POP lr
    JMP mi_pregunta
ovp_1:
    ST r0, r0, PQ_MU            ; vuelve a hablar
    LD r1, r0, MR_P
    ST r1, r0, putn
ovp_r:
    RET
ov_linea:                       ; (tk_pq2) la linea que traia, o una nueva -> r1 = largo, como tk_linea
    LD r3, r0, MR_L
    JNZ r3, ovl_1
    PUSH lr
    CALL tk_linea
    POP lr
    MOV r2, r1
    ADDI r2, 1
    JNZ r2, ovl_2
    ST r0, r0, MG_CL            ; (se cerro la entrada: no hay nada que seguir)
    RET
ovl_2:                          ; (la BIOS lee el teclado como si fuera ingles: en uno espanol, la tecla del - da /)
    LD r2, r0, TKB
    SEQI r2, 47
    JZ r2, ovp_r
    LI r2, 45
    ST r2, r0, TKB
    RET
ovl_1:
    ST r0, r0, MR_L
    ST r3, r0, TK_LEN
    PUSH lr
    PUSH r3
    LI r1, MR_T
    LI r2, TKB
    CALL copiar
    POP r1
    POP lr
    JMP ovl_2
ov_num:                         ; (tk_pn2) no es 1, 2 ni 3 entradas (r1 = lo que se decia) ; con 4 a 6, lo arma con lo que sabe
    LD r2, r0, TKN
    ADDI r2, -4
    SLTI r2, 3
    JZ r2, puts
    JMP me_empieza
ov_busca:                       ; (mi_nom) lo que se escribio es una cuenta, o el nombre de una grande? si no, lo de siempre
    LI r3, 0
    LD r2, r0, TK_LEN
ovb_l:
    MOV r1, r3
    SLT r1, r2
    JZ r1, ovb_n
    LD r1, r3, TKB
    MOV r4, r1
    SEQI r4, 61
    JNZ r4, mg_define
    MOV r4, r1
    SEQI r4, 41                 ; (un ) sin su ( : es un = de un teclado espanol, leido por la BIOS como si fuera ingles)
    JNZ r4, ovb_t
    SEQI r1, 40
    JNZ r1, ovb_n
    ADDI r3, 1
    JMP ovb_l
ovb_t:                          ; las demas teclas, tambien: ] = + ; / = - ; } = * ; & = / ; y * ( = ( )
    MOV r5, r2                  ; (de atras para adelante ; r6 = parentesis que faltan abrir: un * que no abre ninguno es del teclado numerico, y es un por)
    LI r6, 0
ovt_l:
    ADDI r5, -1
    LD r1, r5, TKB
    LI r4, ovt_t
ovt_b:
    LD r7, r4, 0
    JZ r7, ovt_n
    ADDI r4, 2
    SUB r7, r1
    JNZ r7, ovt_b
    MOV r7, r1
    SEQI r7, 40
    ADD r6, r7
    SEQI r1, 42
    JZ r1, ovt_p
    JZ r6, ovt_n
    ADDI r6, -1
ovt_p:
    LD r1, r4, -1
    ST r1, r5, TKB
ovt_n:
    JNZ r5, ovt_l
    JMP mg_define
ovt_t:      .word 41, 61, 40, 41, 42, 40, 93, 43, 125, 42, 38, 47, 47, 45, 0
ovb_n:
    PUSH lr
    CALL mi_busca
    POP lr
    JNZ r1, ovb_r
    LIW r2, 0x6F626F72          ; tk69: no la sabe ; es "robot"?
    LD r3, r0, MI_T
    SUB r2, r3
    JNZ r2, ovp_r
    LD r2, r0, MI_T+1
    SEQI r2, 116
    JZ r2, ovp_r
    LI r1, 1                    ; (sectores 87, 88 y 90 a 94)
    LI r2, 87
    LI r3, 0xB400
    LI r4, 2
    CALL mi_disco
    LI r2, 90
    LI r3, 0xB600
    LI r4, 2
    CALL mi_disco
    LI r2, 68
    LI r3, 0xB800
    LI r4, 1
    CALL mi_disco
    JMP rb_empieza
ovb_r:
    LD r2, r0, MI_BO
    JNZ r2, ovp_r
    LD r2, r6, 7
    SHRI r2, 8
    JZ r2, ovp_r
    JMP mg_abre

ov_fin:                         ; (tk_eof) termino una cosa: sigue con lo que quedo a medias, o pregunta que mas
    LD r5, r0, MG_CL
    JZ r5, ovf_1
    LI r6, 0
ovf_d:
    MOV r1, r6
    SHRI r1, 2
    LD r1, r1, MG_CL+1
    MOV r2, r6
    ANDI r2, 3
    SHLI r2, 3
    SHR r1, r2
    ANDI r1, 255
    ST r1, r6, MR_T
    ADDI r6, 1
    MOV r1, r6
    SUB r1, r5
    JNZ r1, ovf_d
    ST r5, r0, MR_L
    JMP ov_rein
ovf_1:
    LI r1, str_ov1
    CALL puts
    CALL tk_linea
rb_s7:
    MOV r3, r1
    ADDI r1, 1
    JZ r1, ovf_c
    JZ r3, ovf_a
    ST r3, r0, MR_L
    LI r1, TKB
    LI r2, MR_T
    CALL copiar
ov_rein:                        ; empieza de nuevo sin apagar: el programa otra vez del disco, y la memoria en 0 (menos esto)
    LI r3, 0
ovr_s:
    ST r3, r0, DISK_SEC
    MOV r1, r3
    SHLI r1, 8
    ST r1, r0, DISK_ADDR
    LI r1, 1
    ST r1, r0, DISK_CMD
    ADDI r3, 1
    MOV r1, r3
    SLTI r1, KSECT
    JNZ r1, ovr_s
    LI r3, 0x4000
ovr_z:
    ST r0, r3, 0
    ADDI r3, 1
    MOV r1, r3
    SEQI r1, 0x9000
    JZ r1, ovr_1
    LI r3, 0xA000
ovr_1:
    MOV r1, r3
    SEQI r1, 0xFF00
    JZ r1, ovr_z
    LI sp, 0x8000
    ST r0, r0, CLOCK
    CALL tk_iniciar
    LI r1, 1                    ; callado hasta la primera pregunta (lo que sabe ya lo dijo)
    ST r1, r0, PQ_MU
    LD r1, r0, putn
    ST r1, r0, MR_P
    LD r1, r0, ovp_r
    ST r1, r0, putn
    JMP modo_teclado
ovf_c:
    CALL putnl
ovf_a:
    LI r1, 1
    ST r1, r0, POWER
    HALT

mg_lleva:                       ; deja anotada la linea TKB (o r1 = donde, r2 = largo) para seguir con ella al terminar
    LI r1, TKB
    LD r2, r0, TK_LEN
mg_llev2:
    ST r2, r0, MG_CL
    LI r3, 15
mgl_z:
    ST r0, r3, MG_CL
    ADDI r3, -1
    JNZ r3, mgl_z
mgl_l:                          ; r3 = letra
    LD r4, r1, 0
    ADDI r1, 1
    MOV r5, r3
    ANDI r5, 3
    SHLI r5, 3
    SHL r4, r5
    MOV r5, r3
    SHRI r5, 2
    LD r6, r5, MG_CL+1
    OR r6, r4
    ST r6, r5, MG_CL+1
    ADDI r3, 1
    MOV r4, r3
    SUB r4, r2
    JNZ r4, mgl_l
    RET

; ---- leer la cuenta -------------------------------------------------------
mc_compila:                     ; el texto MG_S -> los pasos MG_TK, la cuenta con todo dicho MG_D, y las entradas MG_NI -> r1 = 0 si se entiende ; 1 no ; 2 falta
    PUSH lr                     ;    MI_T ; 3 se usa a si misma ; 4 MI_T lleva r2 entradas ; 5 demasiadas entradas ; 6 larga
    MOV r1, sp
    ST r1, r0, MC_SP
    LI r1, MG_S
    ST r1, r0, MC_P
    LI r1, MG_D
    ST r1, r0, MC_D
    ST r0, r0, MG_D
    ST r0, r0, MC_LV
    ST r0, r0, MC_MX
    ST r0, r0, MC_N
    ST r0, r0, MG_IN
    CALL mc_expr
    CALL mc_sig
    JNZ r1, mc_mal
    LI r1, 0
    LI r2, 0
    CALL mc_tok
    LD r1, r0, MC_MX
    ST r1, r0, MG_NI
    JZ r1, mc_mal
    LI r1, 0
    POP lr
    RET
mc_mal:
    LI r1, 1
mc_sale:                        ; sale de golpe, con r1 (y r2)
    LD sp, r0, MC_SP
    POP lr
    RET

mc_sig:                         ; salta espacios -> r1 = la letra que sigue (0 = termino)
    LD r2, r0, MC_P
mcs_l:
    LD r1, r2, 0
    MOV r3, r1
    SEQI r3, 32
    ADD r2, r3
    JNZ r3, mcs_l
    ST r2, r0, MC_P
    RET
mc_come:                        ; pasa a la otra, y escribe r1
    LD r2, r0, MC_P
    ADDI r2, 1
    ST r2, r0, MC_P
mc_esc:                         ; r1 = letra, a la cuenta con todo dicho (solo la de afuera)
    LD r2, r0, MC_LV
    JNZ r2, ovp_r
    LD r2, r0, MC_D
    ST r1, r2, 0
    ST r0, r2, 1
    ADDI r2, 1
    ST r2, r0, MC_D
    SEQI r2, MG_D+150
    JNZ r2, mc_larga
    RET
mc_larga:
    LI r1, 6
    JMP mc_sale
mc_esp:
    LI r1, 32
    JMP mc_esc
mc_tok:                         ; r1 = operacion, r2 = dato: un paso mas
    LD r3, r0, MC_N
    MOV r4, r3
    SLTI r4, 158
    JZ r4, mc_larga
    ST r1, r3, MG_TK
    ST r2, r3, MG_TK+1
    ADDI r3, 2
    ST r3, r0, MC_N
    RET

mc_expr:                        ; termino, y mas o menos otros
    PUSH lr
    CALL mc_sig
    SEQI r1, 45
    JZ r1, mcx_0
    LI r1, 1                    ; (empieza con menos: 0 menos eso)
    LI r2, 0
    CALL mc_tok
    LI r6, 45
    LI r5, 5
    PUSH r5
    LI r1, 45
    CALL mc_come
    JMP mcx_t
mcx_0:
    CALL mc_term
mcx_l:
    CALL mc_sig
    LI r5, 4
    MOV r6, r1
    SEQI r6, 43
    JNZ r6, mcx_o
    LI r5, 5
    MOV r6, r1
    SEQI r6, 45
    JNZ r6, mcx_o
    POP lr
    RET
mcx_o:
    PUSH r5
    PUSH r1
    CALL mc_esp
    POP r1
    CALL mc_come
    CALL mc_esp
mcx_t:
    CALL mc_term
    POP r1
    LI r2, 0
    CALL mc_tok
    JMP mcx_l
mc_term:                        ; factor, y por o dividido otros
    PUSH lr
    CALL mc_fac
mct_l:
    CALL mc_sig
    LI r5, 6
    MOV r6, r1
    SEQI r6, 42
    JNZ r6, mct_o
    LI r5, 7
    MOV r6, r1
    SEQI r6, 47
    JNZ r6, mct_o
    POP lr
    RET
mct_o:
    PUSH r5
    CALL mc_come
    CALL mc_fac
    POP r1
    LI r2, 0
    CALL mc_tok
    JMP mct_l
mc_fac:                         ; un numero, una letra, una mision, o una cuenta entre parentesis
    PUSH lr
    CALL mc_sig
    SEQI r1, 40
    JZ r1, mcf_1
    LI r1, 40
    CALL mc_come
    CALL mc_expr
mcf_c:                          ; el ) que cierra
    CALL mc_sig
    SEQI r1, 41
    JZ r1, mc_mal
    LI r1, 41
    CALL mc_come
    POP lr
    RET
mcf_1:
    CALL mc_pal
    JZ r1, mc_mal
    PUSH r1
    CALL mc_copia
    POP r1
    JNZ r6, mcf_2
    LI r1, 1                    ; un numero
    MOV r2, r7
    CALL mc_tok
    POP lr
    RET
mcf_2:
    SEQI r1, 1
    JZ r1, mcf_3
    LD r2, r0, MI_T             ; una letra sola: una entrada
    ADDI r2, -97
    MOV r1, r2
    SLTI r1, 8
    JZ r1, mcf_3
    MOV r1, r2
    ADDI r1, 1
    LD r3, r0, MC_MX
    SLT r3, r1
    JZ r3, mcf_e
    ST r1, r0, MC_MX
mcf_e:
    LI r1, 2
    CALL mc_tok
    POP lr
    RET
mcf_3:                          ; una mision
    LI r5, 4                    ; (ella misma?)
mcf_m:
    LD r1, r5, MI_T
    LD r2, r5, MG_NO
    SUB r1, r2
    JNZ r1, mcf_4
    ADDI r5, -1
    MOV r1, r5
    ADDI r1, 1
    JNZ r1, mcf_m
mcf_y:
    LI r1, 3
    JMP mc_sale
mcf_4:
    CALL mi_busca
    JZ r1, mcf_f
    CALL mg_sirve               ; (y en el disco esta sana)
    JNZ r1, mcf_5
mcf_f:
    LI r1, 2
    JMP mc_sale
mcf_5:
    LD r1, r0, MI_N             ; r11 = cual | 256 si es otra grande ; r12 = sus entradas ; r13 = las que ya tiene
    LD r2, r6, 7
    MOV r12, r2
    ANDI r12, 255
    SHRI r2, 8
    SHLI r2, 8
    OR r1, r2
    MOV r11, r1
    LI r13, 0
    CALL mc_sig
    SEQI r1, 40
    JZ r1, mcf_i
    LI r1, 40                   ; con sus entradas dichas
    CALL mc_come
mcf_a:
    PUSH r11
    PUSH r12
    PUSH r13
    CALL mc_expr
    POP r13
    POP r12
    POP r11
    ADDI r13, 1
    CALL mc_sig
    MOV r2, r1
    SEQI r2, 44
    JZ r2, mcf_z
    CALL mc_come
    CALL mc_esp
    JMP mcf_a
mcf_z:
    MOV r2, r12
    SUB r2, r13
    JNZ r2, mcf_w
    SEQI r1, 41
    JZ r1, mc_mal
    LI r1, 41
    CALL mc_come
    JMP mcf_p
mcf_w:
    MOV r2, r11                 ; (el nombre, para decirlo)
    ANDI r2, 255
    CALL mg_nomt
    MOV r2, r12
    LI r1, 4
    JMP mc_sale
mcf_i:                          ; sin decir sus entradas: las letras que siguen
    LI r1, 40
    CALL mc_esc
mcf_j:
    LD r2, r0, MC_MX
    MOV r1, r2
    SLTI r1, 8
    JNZ r1, mcf_k
    LI r1, 5
    JMP mc_sale
mcf_k:
    MOV r1, r2
    ADDI r1, 1
    ST r1, r0, MC_MX
    PUSH r2
    LI r1, 2
    CALL mc_tok
    POP r1
    ADDI r1, 97
    CALL mc_esc
    ADDI r13, 1
    MOV r1, r13
    SUB r1, r12
    JZ r1, mcf_q
    LI r1, 44
    CALL mc_esc
    CALL mc_esp
    JMP mcf_j
mcf_q:
    LI r1, 41
    CALL mc_esc
mcf_p:
    MOV r2, r12                 ; el paso: hacer esa mision
    SHLI r2, 8
    MOV r1, r11
    ANDI r1, 255
    OR r2, r1
    MOV r1, r11
    SHRI r1, 8
    JNZ r1, mcf_g
    LI r1, 3
    CALL mc_tok
    POP lr
    RET
mcf_g:                          ; otra grande: su cuenta, ahi mismo, con sus entradas
    LI r1, 8
    CALL mc_tok
    LD r1, r0, MC_LV
    ADDI r1, 1
    MOV r2, r1
    SLTI r2, 5
    JZ r2, mcf_y
    LD r2, r0, MC_P
    PUSH r2
    LD r2, r0, MC_MX
    PUSH r2
    PUSH r11
    ST r1, r0, MC_LV
    ST r0, r0, MC_MX
    SHLI r1, 7
    ADDI r1, MG_S
    ST r1, r0, MC_P
    PUSH r1
    MOV r1, r11
    ANDI r1, 255
    ST r1, r0, MI_N
    LI r1, 1
    CALL mi_datos
    LI r1, MI_BUF
    POP r2
    LI r3, 128
    CALL copiar
    CALL mc_expr
    CALL mc_sig
    JNZ r1, mc_mal
    POP r11
    POP r1
    ST r1, r0, MC_MX
    POP r1
    ST r1, r0, MC_P
    LD r1, r0, MC_LV
    ADDI r1, -1
    ST r1, r0, MC_LV
    LI r1, 9
    MOV r2, r11
    ANDI r2, 255
    CALL mc_tok
    POP lr
    RET

mc_pal:                         ; una palabra (hasta un signo) -> MI_T (de a 4 letras), r1 = cuantas letras ; r6 = 0: es el numero r7
    PUSH lr
    LI r1, 6
mcp_z:
    ADDI r1, -1
    ST r0, r1, MI_T
    JNZ r1, mcp_z
    LD r3, r0, MC_P
    ST r3, r0, MC_A
    LI r5, 0
    LI r6, 0
    LI r7, 0
    LI r8, 0                    ; r8 = espacios que quedaron (cuentan si viene otra letra)
mcp_l:
    LD r1, r3, 0
    JZ r1, mcp_f
    MOV r2, r1
    SEQI r2, 61
    JNZ r2, mcp_f
    MOV r2, r1
    ADDI r2, -40
    SLTI r2, 8
    JNZ r2, mcp_f
    ADDI r3, 1
    MOV r2, r1
    SEQI r2, 32
    ADD r8, r2
    JNZ r2, mcp_l
    OR r6, r8                   ; (dos numeros con un espacio: no es un numero)
    MOV r2, r1
    ADDI r2, -48
    MOV r4, r2
    SLTI r4, 10
    JZ r4, mcp_n
    MOV r4, r7
    SHRI r4, 27
    JNZ r4, mc_mal              ; (demasiado grande)
    MULI r7, 10
    ADD r7, r2
    JMP mcp_e
mcp_n:
    LI r6, 1
mcp_e:
    JZ r8, mcp_c
    ADDI r8, -1
    MOV r9, r1
    LI r1, 32
    CALL mcp_g
    MOV r1, r9
    JMP mcp_e
mcp_c:
    CALL mcp_g
    JMP mcp_l
mcp_f:
    ST r3, r0, MC_P
    SUB r3, r8
    ST r3, r0, MC_B
    MOV r1, r5
    POP lr
    RET
mcp_g:                          ; r1 = una letra mas (hasta 20)
    MOV r2, r5
    SLTI r2, 20
    JZ r2, ovp_r
    MOV r2, r5
    ANDI r2, 3
    SHLI r2, 3
    SHL r1, r2
    MOV r2, r5
    SHRI r2, 2
    LD r4, r2, MI_T
    OR r4, r1
    ST r4, r2, MI_T
    ADDI r5, 1
    RET
mc_copia:                       ; la palabra, a la cuenta con todo dicho ; no toca r6, r7
    PUSH lr
mco_l:
    LD r3, r0, MC_A
    LD r1, r0, MC_B
    SUB r1, r3
    JZ r1, sal_x
    LD r1, r3, 0
    ADDI r3, 1
    ST r3, r0, MC_A
    CALL mc_esc
    JMP mco_l

mg_nomt:                        ; el nombre de la mision r2 -> MI_T
    SHLI r2, 4
    ADDI r2, MI_DIR+1
    MOV r1, r2
    LI r2, MI_T
    JMP mi_seis
mg_sirve:                       ; la mision MI_N (r6 = su lugar): en el disco esta sana? -> r1 = 1 ; si no, la borra del directorio
    PUSH lr
    LI r1, 1
    CALL mi_datos
    CALL mi_suma
    LD r2, r6, 10
    SUB r1, r2
    JZ r1, sal_1
    ST r0, r6, 0
    JMP sal_0

; ---- hacer la cuenta -------------------------------------------------------
mg_pone:                        ; instala la mision r1 (si no es la que ya esta)
    LD r2, r0, MG_IN
    ADDI r1, 1
    SUB r2, r1
    JZ r2, ovp_r
    ST r1, r0, MG_IN
    PUSH lr
    ADDI r1, -1
    ST r1, r0, MI_N
    LI r1, 1
    CALL mi_datos
    LI r1, CA_REG
    LI r2, MI_BUF
    CALL mt_volver
    LD r6, r0, MI_N
    SHLI r6, 4
    ADDI r6, MI_DIR
    LD r1, r6, 7
    ST r1, r0, TK_NIN
    LD r1, r6, 8
    ST r1, r0, TK_K
    LD r1, r6, 9
    ST r1, r0, TK_NT
    LI r1, NMIS
    ST r1, r0, P_MIS
    POP lr
    RET
mg_corre:                       ; lo que da la instalada, con PQ_X -> r1
    LD r1, r0, CZ_ON
    JZ r1, pq_corre
    LD r1, r0, PQ_X
    LD r2, r0, PQ_X+1
    JMP cz_pred

mv_hace:                        ; los pasos MG_TK con las entradas MG_X -> r1 = MG_V ; las partes, en MG_PA
    PUSH lr
    ST r0, r0, MV_I
    ST r0, r0, MG_NP
    LI r1, MG_VS
    ST r1, r0, MV_S
    LI r1, MG_X
    ST r1, r0, MV_F
    LI r1, MG_FR
    ST r1, r0, MV_FP
mvh_l:
    LD r7, r0, MV_I
    LD r1, r7, MG_TK
    LD r2, r7, MG_TK+1
    ADDI r7, 2
    ST r7, r0, MV_I
    LD r6, r0, MV_S             ; r6 = el primer lugar libre de la pila
    LD r1, r1, mvh_t
    JR r1
mvh_t:      .word mvh_f, mvh_n, mvh_e, mvh_m, mvh_o, mvh_o, mvh_o, mvh_o, mvh_g, mvh_c
mvh_f:
    LD r1, r6, -1
    ST r1, r0, MG_V
    POP lr
    RET
mvh_e:                          ; una entrada
    LD r3, r0, MV_F
    ADD r2, r3
    LD r2, r2, 0
mvh_n:                          ; un numero
    ST r2, r6, 0
    ADDI r6, 1
mvh_s:
    ST r6, r0, MV_S
    JMP mvh_l
mvh_o:                          ; mas, menos, por, dividido
    LD r3, r7, MG_TK-2
    LD r1, r6, -2
    LD r2, r6, -1
    ADDI r6, -1
    ADDI r3, -4
    JZ r3, mvo_s
    ADDI r3, -1
    JZ r3, mvo_r
    ADDI r3, -1
    JZ r3, mvo_m
    MOV r5, r1                  ; dividido, con signo
    XOR r5, r2
    SHRI r5, 31
    MOV r4, r1
    SHRI r4, 31
    JZ r4, mvo_1
    LI r4, 0
    SUB r4, r1
    MOV r1, r4
mvo_1:
    MOV r4, r2
    SHRI r4, 31
    JZ r4, mvo_2
    LI r4, 0
    SUB r4, r2
    MOV r2, r4
mvo_2:
    DIV r1, r2
    JZ r5, mvo_f
    LI r4, 0
    SUB r4, r1
    MOV r1, r4
    JMP mvo_f
mvo_s:
    ADD r1, r2
    JMP mvo_f
mvo_r:
    SUB r1, r2
    JMP mvo_f
mvo_m:
    MUL r1, r2
mvo_f:
    ST r1, r6, -1
    JMP mvh_s
mvh_m:                          ; una mision: r2 = entradas << 8 | cual
    CALL mvh_p
    LD r3, r5, 1
    SUB r6, r3
    ST r6, r0, MV_S
    PUSH r5
    LI r4, 0
mvm_l:
    MOV r1, r6
    ADD r1, r4
    LD r1, r1, 0
    ST r1, r4, PQ_X
    ADDI r4, 1
    MOV r1, r4
    SUB r1, r3
    JNZ r1, mvm_l
    LD r1, r5, 0
    CALL mg_pone
    CALL mg_corre
    POP r5
    ST r1, r5, 10
    CALL mg_fuera
    LD r1, r5, 10
    LD r6, r0, MV_S
    ST r1, r6, 0
    ADDI r6, 1
    JMP mvh_s
mg_fuera:                       ; la parte r5 (instalada): alguna de sus entradas cae fuera de lo que mostraron sus ejemplos? -> su palabra 11
    ST r0, r5, 11
    LD r8, r0, TK_NIN
mfu_c:
    ADDI r8, -1
    MOV r1, r5
    ADD r1, r8
    LD r7, r1, 2                ; r7 = la entrada ; r3, r4 = 1: algun ejemplo la tiene o es menor ; o es mayor
    LI r3, 0
    LI r4, 0
    MOV r6, r8
    ADDI r6, MGEN+4
    LD r9, r0, TK_K
mfu_l:
    JZ r9, mfu_f
    LD r1, r6, 0
    MOV r2, r1
    SUB r2, r7
    JZ r2, mfu_n                ; (justo esa)
    SLT r1, r7
    OR r3, r1
    XORI r1, 1
    OR r4, r1
    MOV r1, r3
    AND r1, r4
    JNZ r1, mfu_n
    LD r1, r0, TK_NIN
    ADD r6, r1
    ADDI r6, 1
    ADDI r9, -1
    JMP mfu_l
mfu_n:
    JNZ r8, mfu_c
    RET
mfu_f:
    LI r1, 1
    ST r1, r5, 11
    RET
mvh_g:                          ; otra grande: un nivel nuevo, con sus entradas
    CALL mvh_p
    LD r4, r0, MV_FP
    LD r1, r0, MV_F
    ST r1, r4, 0
    LD r3, r5, 1
    SUB r6, r3
    ST r6, r4, 1                ; donde va a quedar lo que de
    ST r6, r0, MV_S
    MOV r1, r4
    ADDI r1, 2
    ST r1, r0, MV_F
    MOV r2, r1
    MOV r1, r6
    ADDI r4, 12
    ST r4, r0, MV_FP
    ST r5, r4, -2               ; (la parte)
    CALL copiar
    JMP mvh_l
mvh_c:                          ; ... y termina
    LD r4, r0, MV_FP
    ADDI r4, -12
    ST r4, r0, MV_FP
    LD r1, r4, 0
    ST r1, r0, MV_F
    LD r1, r6, -1
    LD r6, r4, 1
    ST r1, r6, 0
    LD r5, r4, 10
    ST r1, r5, 10
    ADDI r6, 1
    JMP mvh_s
mvh_p:                          ; anota una parte: r2 = entradas << 8 | cual ; sus entradas son lo ultimo de la pila (r6) -> r5 = donde
    LD r5, r0, MG_NP
    MOV r1, r5
    SLTI r1, 11
    ADD r1, r5
    ST r1, r0, MG_NP            ; (si son mas de 12, la ultima se pisa)
    MULI r5, 12
    ADDI r5, MG_PA
    MOV r1, r2
    ANDI r1, 255
    ST r1, r5, 0
    SHRI r2, 8
    ST r2, r5, 1
    MOV r3, r6
    SUB r3, r2
    MOV r4, r5
mvp_l:
    LD r1, r3, 0
    ST r1, r4, 2
    ADDI r3, 1
    ADDI r4, 1
    ADDI r2, -1
    JNZ r2, mvp_l
    ST r0, r5, 11
    RET

; ---- escribir ---------------------------------------------------------------
mg_putn:                        ; r1, con su signo
    MOV r2, r1
    SHRI r2, 31
    JZ r2, putn
    PUSH lr
    PUSH r1
    LI r1, 45
    CALL putc
    POP r2
    LI r1, 0
    SUB r1, r2
    CALL putn
    POP lr
    RET
mg_putd:                        ; "nombre = " y la cuenta con todo dicho
    PUSH lr
    LI r1, MG_NO
    CALL puts
    LI r1, str_mg1
    CALL puts
    LI r6, MG_D
mpd_l:
    LD r1, r6, 0
    JZ r1, mpd_f
    CALL putc
    ADDI r6, 1
    JMP mpd_l
mpd_f:
    CALL putnl
    POP lr
    RET
mg_nomp:                        ; escribe el nombre de la parte r7 (su lugar en MG_PA)
    LD r1, r7, 0
    SHLI r1, 4
    ADDI r1, MI_DIR+1
    JMP puts
mg_args:                        ; escribe las entradas de la parte r7 ; r8 = lo que va entre una y otra
    PUSH lr
    LI r9, 0
mga_l:
    MOV r1, r7
    ADD r1, r9
    LD r1, r1, 2
    CALL mg_putn
    ADDI r9, 1
    LD r1, r7, 1
    SUB r1, r9
    JZ r1, sal_x
    MOV r1, r8
    CALL puts
    JMP mga_l
mg_repe:                        ; la parte r7 ya estaba antes, igual? -> r1 = 1
    LI r5, MG_PA
mgr_l:
    MOV r1, r5
    SUB r1, r7
    JZ r1, mgr_0
    LI r4, 10
mgr_p:
    ADDI r4, -1
    MOV r1, r5
    ADD r1, r4
    LD r1, r1, 0
    MOV r2, r7
    ADD r2, r4
    LD r2, r2, 0
    LD r3, r7, 1                ; (solo hasta sus entradas)
    ADDI r3, 1
    SLT r3, r4
    JNZ r3, mgr_q
    SUB r1, r2
    JNZ r1, mgr_n
mgr_q:
    JNZ r4, mgr_p
    LI r1, 1
mgr_0:
    RET
mgr_n:
    ADDI r5, 12
    JMP mgr_l
mg_partes:                      ; "   alquiler(6, 100) = 2300 ; luz(45) = 360"
    PUSH lr
    LD r1, r0, MG_NP
    JZ r1, sal_x
    ST r0, r0, MG_I
    LI r7, MG_PA
mgp_l:
    CALL mg_repe
    JNZ r1, mgp_n
    LI r1, str_mg2
    LD r2, r0, MG_I
    JZ r2, mgp_1
    LI r1, str_mg3
mgp_1:
    CALL puts
    CALL mg_nomp
    LI r1, 40
    CALL putc
    LI r8, str_mg4
    CALL mg_args
    LI r1, str_mg5
    CALL puts
    LD r1, r7, 10
    CALL mg_putn
    LD r1, r7, 11
    JZ r1, mgp_n
    LI r1, str_mi9
    CALL puts
mgp_n:
    ADDI r7, 12
    LD r1, r0, MG_I
    ADDI r1, 1
    ST r1, r0, MG_I
    LD r2, r0, MG_NP
    SUB r1, r2
    JNZ r1, mgp_l
    CALL putnl
    POP lr
    RET

; ---- escribir una cuenta nueva ----------------------------------------------
mg_define:                      ; "nombre = cuenta" (r3 = donde esta el =)
    LD r1, r0, TK_LEN
    PUSH r1
    PUSH r3
    ST r3, r0, TK_LEN
    CALL mi_lee                 ; el nombre
    POP r3
    POP r2
    ST r2, r0, TK_LEN
    JZ r1, mgd_mal
    CALL mg_toma
    LI r1, MI_T
    LI r2, MG_NO
    CALL mi_seis
    CALL mi_busca               ; ya hay una chica que se llama asi?
    JZ r1, mgd_1
    LD r2, r6, 7
    SHRI r2, 8
    JNZ r2, mgd_1
    LI r1, str_mg6
    CALL puts
    JMP mgd_v
mgd_1:
    CALL mc_compila
    JZ r1, mgd_ok
    CALL mg_error
    JNZ r1, mgd_v
    CALL mg_lleva               ; le falta una: se la piden, y despues sigue con esta linea
    JMP mg_ensena
mgd_v:                          ; de nuevo la primera pregunta
    JMP tk_pq
mgd_mal:
    LI r1, str_mg7
    CALL puts
    JMP tk_pq
mgd_ok:
    CALL mg_guarda
    JNZ r1, tk_fin              ; (no hay lugar)
    JMP mg_usa
mg_toma:                        ; lo que sigue al = (r3) de la linea TKB, en minusculas -> MG_S
    LI r4, MG_S
    LD r5, r0, TK_LEN
mgt_l:
    ADDI r3, 1
    MOV r1, r3
    SLT r1, r5
    JZ r1, mgt_f
    LD r1, r3, TKB
    MOV r2, r1
    ADDI r2, -65
    SLTI r2, 26
    SHLI r2, 5
    ADD r1, r2
    ST r1, r4, 0
    ADDI r4, 1
    JMP mgt_l
mgt_f:
    ST r0, r4, 0
    RET
mg_ensena:                      ; la que falta (MI_T): queda como nombre de lo que se ensene ahora
    CALL mi_guarda_nom
    JMP tk_pq2
mg_error:                       ; r1 = que paso (mc_compila), y lo dice -> r1 = 0 si es que falta una (MI_T)
    PUSH lr
    MOV r5, r1
    PUSH r2
    SEQI r1, 1
    LI r2, str_mg7
    JNZ r1, mge_d
    MOV r1, r5
    SEQI r1, 3
    LI r2, str_mg8
    JNZ r1, mge_d
    MOV r1, r5
    SEQI r1, 5
    LI r2, str_mg9
    JNZ r1, mge_d
    MOV r1, r5
    SEQI r1, 6
    LI r2, str_mgn
    JNZ r1, mge_d
    SEQI r5, 4
    JNZ r5, mge_4
    LI r1, str_mga              ; "Me falta "
    CALL puts
    LI r1, MI_T
    CALL puts
    LI r1, str_mgb
    CALL puts
    POP r2
    JMP sal_0
mge_4:
    LI r1, MI_T
    CALL puts
    LI r1, str_mgc
    CALL puts
    POP r1
    CALL putn
    LI r1, str_mgd
    CALL puts
    JMP sal_1
mge_d:
    MOV r1, r2
    CALL puts
    POP r2
    JMP sal_1

mg_guarda:                      ; la cuenta MG_S (y su nombre MG_NO), al disco -> r1 = 0 si habia lugar
    PUSH lr
    LI r1, MG_NO
    LI r2, MI_T
    CALL mi_seis
    CALL mi_busca
    JNZ r1, mgg_h
    LI r5, 0
    LI r6, MI_DIR
mgg_l:
    LD r1, r6, 0
    JZ r1, mgg_n
    ADDI r6, 16
    ADDI r5, 1
    MOV r1, r5
    SEQI r1, 16
    JZ r1, mgg_l
    LI r1, str_mi11
    CALL puts
    JMP sal_1
mgg_n:
    ST r5, r0, MI_N
mgg_h:
    LI r2, 1024
mgg_z:
    ADDI r2, -1
    ST r0, r2, MI_BUF
    JNZ r2, mgg_z
    LI r1, MG_S
    LI r2, MI_BUF
    LI r3, 128
    CALL copiar
    LI r1, MG_NO
    MOV r2, r6
    ADDI r2, 1
    CALL mi_seis
    LD r1, r0, MG_NI
    ORI r1, 256
    ST r1, r6, 7
    ST r0, r6, 8
    ST r0, r6, 9
    CALL mi_suma
    ST r1, r6, 10
    LIW r1, MI_MAR
    ST r1, r6, 0
    LI r1, 2
    CALL mi_datos
    LI r1, 2
    CALL mi_dirs
    LI r1, str_mi12
    CALL puts
    LI r1, MG_NO
    CALL puts
    LI r1, str_mi13
    CALL puts
    JMP sal_0

; ---- usarla -----------------------------------------------------------------
mg_abre:                        ; (ov_busca) el nombre de una grande: MI_N, r6
    CALL mg_sirve
    JZ r1, mga_no
    LI r1, MI_T
    LI r2, MG_NO
    CALL mi_seis
    LI r1, MI_BUF
    LI r2, MG_S
    LI r3, 128
    CALL copiar
    CALL mc_compila
    JZ r1, mg_usa
    CALL mg_error
    JNZ r1, mgd_v
    LI r1, TKB                  ; le falta una parte (se olvido, o se arruino): se la piden, y despues sigue con esta
    LD r2, r0, TK_LEN
    CALL mg_llev2
    JMP mg_ensena
mga_no:
    LI r1, 0
    JMP mi_nose
mg_usa:
    CALL mg_putd
    ST r0, r0, MG_HA
mgu_l:
    LI r1, MG_NO
    CALL puts
    LI r1, str_mge
    CALL puts
    LI r6, 0
mgu_e:
    CALL putsp
    MOV r1, r6
    ADDI r1, 97
    CALL putc
    ADDI r6, 1
    MOV r1, r6
    LD r2, r0, MG_NI
    SUB r1, r2
    JNZ r1, mgu_e
    LI r1, str_mgf
    CALL puts
    CALL tk_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, mgu_f
    LD r2, r0, TKB
    ORI r2, 32
    SEQI r2, 110
    LD r3, r0, MG_HA
    AND r2, r3
    JNZ r2, mg_no
    LD r3, r0, TK_LEN           ; (con un signo menos: todavia no)
mgu_n:
    ADDI r3, -1
    LD r1, r3, TKB
    SEQI r1, 45
    JNZ r1, mgu_m
    JNZ r3, mgu_n
    CALL mg_numeros
    LD r2, r0, MG_NI
    SUB r1, r2
    JZ r1, mgu_c
    LI r1, str_mgg              ; "Van "
    CALL puts
    LD r1, r0, MG_NI
    CALL putn
    LI r1, str_mgd
    CALL puts
    JMP mgu_l
mgu_m:
    LI r1, str_mgo
    CALL puts
    JMP mgu_l
mgu_f:
    ST r0, r0, TK_CONF
    JMP tk_fin
mgu_c:
    LI r1, MG_L
    LI r2, MG_X
    LI r3, 8
    CALL copiar
    CALL mg_da
    JMP mgu_l
mg_da:                          ; hace la cuenta y la muestra
    PUSH lr
    CALL mv_hace
    CALL mg_partes
    LI r1, str_tka
    CALL puts
    LD r1, r0, MG_V
    CALL mg_putn
    CALL putnl
    LI r1, 1
    ST r1, r0, MG_HA
    POP lr
    RET
mg_numeros:                     ; los numeros de la linea TKB -> MG_L, r1 = cuantos (hasta 9) ; otra cosa los separa ; 99 = uno demasiado grande
    LI r3, 0                    ; r3 = letra, r4 = cuantos, r5 = el que se arma, r6 = 1: hay uno empezado
    LI r4, 0
    LI r5, 0
    LI r6, 0
mgn_l:
    LD r1, r0, TK_LEN
    SUB r1, r3
    JZ r1, mgn_c
    LD r1, r3, TKB
    ADDI r3, 1
    ADDI r1, -48
    MOV r2, r1
    SLTI r2, 10
    JZ r2, mgn_c
    MOV r2, r5
    SHRI r2, 27
    JNZ r2, mgn_g
    MULI r5, 10
    ADD r5, r1
    LI r6, 1
    JMP mgn_l
mgn_c:                          ; termina uno
    JZ r6, mgn_s
    ST r5, r4, MG_L
    ADDI r4, 1
    MOV r1, r4
    SEQI r1, 10
    JNZ r1, mgn_g
    LI r5, 0
    LI r6, 0
mgn_s:
    LD r1, r0, TK_LEN
    SUB r1, r3
    JNZ r1, mgn_l
    MOV r1, r4
    RET
mgn_g:
    LI r1, 99
    RET

; ---- "no": que parte esta mal? -------------------------------------------------
mg_no:
    LD r1, r0, MG_NO            ; (tk69: una armada sin nombre (se llama y): para corregirla, primero que lo tenga)
    SEQI r1, 121
    JNZ r1, mee_c
    LI r1, str_mi8
    CALL puts
    CALL tk_linea
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mg_numeros
    SEQI r1, 1
    JZ r1, mgu_l
    LD r1, r0, MG_L
    LD r2, r0, TKB
    SEQI r2, 45
    JZ r2, mgq_p
    LI r1, 0
    LD r2, r0, MG_L
    SUB r1, r2
mgq_p:
    ST r1, r0, MG_W             ; MG_W = lo que tenia que dar
    LD r2, r0, MG_V
    SUB r1, r2
    JNZ r1, mgq_0
    LI r1, str_mgh
    CALL puts
    JMP mgu_l
mgq_0:
    ST r0, r0, MG_J
mgq_l:                          ; cada parte (las chicas, una vez cada una)
    LD r1, r0, MG_J
    LD r2, r0, MG_NP
    SUB r2, r1
    JZ r2, mgq_c
    MULI r1, 12
    LI r7, MG_PA
    ADD r7, r1
    CALL mg_repe
    JNZ r1, mgq_n
    LD r1, r7, 0
    SHLI r1, 4
    LD r1, r1, MI_DIR+7
    SHRI r1, 8
    JNZ r1, mgq_n
    CALL mg_parte
    JNZ r1, mg_culpa
mgq_n:
    LD r1, r0, MG_J
    ADDI r1, 1
    ST r1, r0, MG_J
    JMP mgq_l
mgq_c:                          ; las chicas estan bien ; y las partes que son otra cuenta? (de la de mas adentro a la de mas afuera)
    LD r1, r0, MG_NP
    ST r1, r0, MG_J
mgq_u:
    LD r1, r0, MG_J
    JZ r1, mgq_v
    ADDI r1, -1
    ST r1, r0, MG_J
    MULI r1, 12
    LI r7, MG_PA
    ADD r7, r1
    CALL mg_repe
    JNZ r1, mgq_u
    LD r1, r7, 0
    SHLI r1, 4
    LD r1, r1, MI_DIR+7
    SHRI r1, 8
    JZ r1, mgq_u
    CALL mg_parte
    JZ r1, mgq_u
    LD r2, r7, 0                ; lo que esta mal es como se arma esa: se la ensenan de nuevo, y despues sigue con la grande
    MOV r1, r2
    SHLI r1, 4
    ST r0, r1, MI_DIR
    CALL mg_nomt
    LI r1, 2
    CALL mi_dirs
    LI r1, str_mgp
    CALL puts
    CALL mg_nomb
    ST r3, r0, TK_LEN
    CALL mg_lleva
    LI r1, 2
    CALL mg_error
    JMP mg_ensena
mg_parte:                       ; pregunta por la parte r7 -> r1 = 0 si esta bien (o no sabe) ; si no, r2 = lo que tenia que dar ; r7 queda
    PUSH lr
    PUSH r7
    CALL mg_nomp
    LI r1, str_mgi              ; " con "
    CALL puts
    LI r8, str_mgj
    CALL mg_args
    LI r1, str_mgk              ; " me da "
    CALL puts
    LD r1, r7, 10
    CALL mg_putn
    LI r1, str_mgl              ; ". Esta bien? (Enter = si; si no, la salida correcta; n = no se): "
    CALL puts
    CALL tk_linea
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mg_numeros
    POP r7
    SEQI r1, 1
    JZ r1, sal_x
    LD r2, r0, MG_L
    LD r1, r7, 10
    SUB r1, r2
    POP lr
    RET
mgq_v:                          ; las partes estan bien: la cuenta es otra
    LI r1, str_mgm
    CALL puts
    CALL tk_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, mgu_l
    LI r3, 0                    ; (con o sin "nombre =")
    ADDI r3, -1
    LI r4, 0
mgq_i:
    LD r1, r4, TKB
    SEQI r1, 61
    JZ r1, mgq_j
    MOV r3, r4
mgq_j:
    ADDI r4, 1
    LD r1, r0, TK_LEN
    SUB r1, r4
    JNZ r1, mgq_i
    CALL mg_toma
    CALL mc_compila
    JZ r1, mgq_k
    CALL mg_error
    JZ r1, mgq_f
    CALL mg_otravez             ; no se entiende: queda como estaba
    JMP mgu_l
mgq_f:                          ; le falta una: "nombre = cuenta" queda anotado, y se la piden
    LI r1, MI_T
    CALL mi_seis_b
    CALL mg_nomb
    LI r1, 61
    ST r1, r3, TKB
    ADDI r3, 1
    LI r4, MG_S
mgq_g:
    LD r1, r4, 0
    ST r1, r3, TKB
    ADDI r4, 1
    MOV r2, r3
    SLTI r2, 60
    ADD r3, r2
    JNZ r1, mgq_g
    SUB r3, r2
    ST r3, r0, TK_LEN
    CALL mg_lleva
    JMP tk_pq2
mi_seis_b:                      ; el nombre r1 -> MI_NOM
    LI r2, MI_NOM
    JMP mi_seis
mg_nomb:                        ; el nombre de la grande, de a una letra -> TKB, r3 = largo
    LI r3, 0
mgc_l:
    MOV r2, r3
    SHRI r2, 2
    LD r2, r2, MG_NO
    MOV r4, r3
    ANDI r4, 3
    SHLI r4, 3
    SHR r2, r4
    ANDI r2, 255
    JZ r2, mgc_1
    ST r2, r3, TKB
    ADDI r3, 1
    JMP mgc_l
mgc_1:
    RET
mgq_k:
    CALL mg_guarda
    CALL mg_putd
    CALL mg_da
    JMP mgu_l
mg_otravez:                     ; vuelve a leer la que esta en el disco
    PUSH lr
    LI r1, MG_NO
    LI r2, MI_T
    CALL mi_seis
    CALL mi_busca
    LI r1, 1
    CALL mi_datos
    LI r1, MI_BUF
    LI r2, MG_S
    LI r3, 128
    CALL copiar
    CALL mc_compila
    ST r0, r0, MG_HA
    CALL putnl
    POP lr
    RET
mg_culpa:                       ; la parte r7 esta mal: tenia que dar r2 ; se corrige como si la estuviera usando a ella (tk66), y despues sigue con la grande
    ST r2, r0, TKN
    CALL mg_nomb                ; con que linea sigue: el nombre de la grande
    ST r3, r0, TK_LEN
    PUSH r7
    CALL mg_lleva
    POP r7
    LI r1, 1
    ST r1, r0, MG_VU
    LD r1, r7, 0
    PUSH r7
    CALL mg_pone
    POP r7
    LD r2, r7, 0
    PUSH r7
    CALL mg_nomt
    CALL mi_guarda_nom
    POP r7
    MOV r1, r7
    ADDI r1, 2
    LI r2, TKS
    CALL pq_tres
    LI r1, TKS
    LI r2, PQ_X
    CALL pq_tres
    CALL mg_corre
    ST r1, r0, CH+7
    CALL mi_saca
    LI r1, TKS
    LI r2, MI_E
    CALL pq_tres
    LI r1, 1
    ST r1, r0, MI_US
    ST r1, r0, PQ_ON
    ST r1, r0, MI_CA
    JMP tk_cx

; ---- corrigiendo una chica, y con todo lo que sabe no hay regla: quiza lo de antes ya no es asi -----------------
ov_duda:                        ; (mg_nada, mg_nuevo)
    LD r1, r0, MI_US
    JZ r1, ov_arma
    LD r1, r0, MG_NU
    JNZ r1, ovp_r
ov_cambio:                      ; (mg_nada) pregunta por uno de los ejemplos de antes ; si cambio, la aprende de nuevo con lo de ahora ; si no, vuelve, y todo como estaba
    PUSH lr
    LI r1, 1
    ST r1, r0, MG_NU
    CALL mi_datos               ; (la mision guardada: sus ejemplos estan en MI_BUF + 160)
    LI r1, MGEN                 ; una copia de los de ahora, por si no cambio
    LI r2, MI_KM
    LI r3, 96
    CALL copiar
    LD r1, r0, TK_K
    ST r1, r0, MG_NK
    LI r7, 0                    ; r7 = ejemplo ; r8 = cuantos son nuevos (quedan adelante) ; r9 = uno de los de antes
    LI r8, 0
    LI r9, 99
    LD r10, r0, TK_NIN
    ADDI r10, 1                 ; r10 = palabras por ejemplo
ofa_l:
    LD r1, r0, MG_NK
    SUB r1, r7
    JZ r1, ofa_f
    MOV r11, r7
    MUL r11, r10
    ADDI r11, MI_KM+4           ; r11 = el ejemplo
    CALL aj_viejo               ; esta entre los guardados?
    JNZ r1, ofa_si
    LI r5, MI_BUF+164
ofa_g:
    JZ r4, ofa_n
    LI r3, 0
ofa_p:
    MOV r1, r11
    ADD r1, r3
    LD r1, r1, 0
    MOV r2, r5
    ADD r2, r3
    LD r2, r2, 0
    SUB r1, r2
    JNZ r1, ofa_h
    ADDI r3, 1
    MOV r1, r3
    SUB r1, r10
    JNZ r1, ofa_p
ofa_si:
    MOV r9, r11                 ; si
    JMP ofa_s
ofa_h:
    ADD r5, r10
    ADDI r4, -1
    JMP ofa_g
ofa_n:                          ; no: es nuevo
    MOV r1, r11
    MOV r2, r8
    MUL r2, r10
    ADDI r2, MGEN+4
    MOV r3, r10
    CALL copiar
    ADDI r8, 1
ofa_s:
    ADDI r7, 1
    JMP ofa_l
ofa_f:
    MOV r1, r9
    SEQI r1, 99
    JNZ r1, ofa_2
    ST r8, r0, TK_K
    PUSH r9
    LI r1, str_ofa
    CALL puts
    POP r7
    ST r7, r0, MG_J
    LI r9, 0
ofa_e:
    MOV r1, r7
    ADD r1, r9
    LD r1, r1, 0
    CALL putn
    ADDI r9, 1
    LD r1, r0, TK_NIN
    SUB r1, r9
    JZ r1, ofa_d
    CALL putsp
    JMP ofa_e
ofa_d:
    LI r1, str_mgk
    CALL puts
    ADD r7, r9
    LD r1, r7, 0
    CALL putn
    LI r1, str_mgl
    CALL puts
    CALL tk_linea
rb_s8:
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mg_numeros
    SEQI r1, 1
    JZ r1, ofa_2
    LD r7, r0, MG_J             ; con lo de ahora: es otro ejemplo nuevo
    LD r3, r0, TK_NIN
    MOV r1, r7
    ADD r1, r3
    LD r1, r1, 0
    LD r5, r0, MG_L
    MOV r2, r5
    LI r4, 0
    CALL aj_dif0                ; tk70
    JZ r1, ofa_2
    ADDI r3, 1
    LD r2, r0, TK_K
    MOV r4, r2
    ADDI r4, 1
    ST r4, r0, TK_K
    MUL r2, r3
    ADDI r2, MGEN+4
    MOV r6, r2
    ADD r6, r3
    MOV r1, r7
    CALL copiar
    ST r5, r6, -1
    LI r1, str_ofb
    CALL puts
    ST r0, r0, TK_NT            ; (tk69: los reservados eran de los de antes)
    LI sp, 0x7FFF               ; (no vuelve: sigue modo_teclado)
    LD r1, r0, TK_K
    SLTI r1, 3
    JZ r1, tk_res
    CALL pq_ini                 ; (con 2 no alcanza para buscar: pide otro)
    JMP tk_nq
ofa_2:                          ; todo como estaba
    LI r1, MI_KM
    LI r2, MGEN
    LI r3, 96
    CALL copiar
    LD r1, r0, MG_NK
    ST r1, r0, TK_K
    POP lr
    RET

str_ofa:    .str "Y lo que me ensenaste antes, sigue igual? con "
str_ofb:    .str "(entonces cambio: la aprendo de nuevo con lo de ahora)\n"
str_ov1:    .str "Otra cosa? (un nombre, una cuenta, o cuantas entradas ; Enter = apagar): "
str_ov2:    .str "(lo que se hacer se puede juntar: total = "
str_ov3:    .str " + "
str_ov4:    .str ")\n"
str_mg1:    .str " = "
str_mg2:    .str "   "
str_mg3:    .str " ; "
str_mg4:    .str ", "
str_mg5:    .str ") = "
str_mg6:    .str "Ya se hacer eso de otra manera (para cambiarlo, olvidala antes: - y el nombre).\n"
str_mg7:    .str "No entiendo esa cuenta. Por ejemplo: total = alquiler + luz*2\n"
str_mg8:    .str "Se usa a si misma: asi no se puede.\n"
str_mg9:    .str "Son demasiadas entradas (hasta 8).\n"
str_mga:    .str "Me falta "
str_mgb:    .str ". Ensename: Cuantas entradas tiene (1, 2 o 3)? "
str_mgc:    .str " lleva "
str_mgd:    .str " numeros.\n"
str_mge:    .str " (entradas:"
str_mgf:    .str " ; Enter = terminar ; no = esta mal): "
str_mgg:    .str "Van "
str_mgo:    .str "Todavia no se con numeros menores que 0.\n"
str_mgh:    .str "(es lo que da)\n"
str_mgi:    .str " con "
str_mgj:    .str " "
str_mgk:    .str " me da "
str_mgl:    .str ". Esta bien? (Enter = si; si no, la salida correcta; n = no se): "
str_mgp:    .str "Entonces lo que esta mal es como se arma: ensenamela de nuevo.\n"
str_mgn:    .str "Es demasiado larga: partila en dos.\n"
str_mgm:    .str "Las partes estan bien: la cuenta es otra. Escribila de nuevo (Enter = la dejo como estaba): "

; =====================================================================
;  tk68 (sigue): CON 4 A 6 ENTRADAS, Y EJEMPLOS SOLOS, SE DA CUENTA DE COMO SE ARMA CON LO QUE YA SABE.  Parte las entradas en grupos seguidos de 1 a 3 ;
;  cada grupo es una entrada, un producto, una mision, o una mision por la entrada de al lado ; y la salida, la suma de los grupos (con una constante, o con
;  multiplicadores), o una mision de esa suma, o una mision de dos grupos.  Lo que encuentra lo escribe como una cuenta con nombres, y desde ahi es una mas.
; =====================================================================
.equ ME_N,     0xA560           ; entradas, ejemplos
.equ ME_K,     0xA561
.equ ME_C,     0xA562           ; columnas que hay
.equ ME_S,     0xA563           ; (al hacer las columnas) largo del grupo, donde empieza, mision, clase
.equ ME_I,     0xA564
.equ ME_M,     0xA565
.equ ME_KD,    0xA566
.equ ME_E,     0xA567
.equ ME_PA,    0xA568           ; que se prueba: 0 sumas ; 1 sumas con multiplicadores ; 2 una mision de la suma (y quiza de otro grupo)
.equ ME_NG,    0xA569           ; grupos de la que se encontro
.equ ME_OU,    0xA56A           ; mision de afuera + 1 (0 = no hay) ; 256 mas: de dos grupos
.equ ME_KT,    0xA56B           ; constante
.equ ME_CB,    0xA56C           ; costo de la mejor
.equ ME_TO,    0xA56D           ; hasta cuando
.equ ME_W,     0xA56E           ; (escribir) donde va la letra que sigue
.equ ME_H,     0xA56F           ; aciertos, "no se", numero de pregunta
.equ ME_NO,    0xA570
.equ ME_Q,     0xA571
.equ ME_LV,    0xA572
.equ ME_YB,    0xA573           ; bits de lo que cambian las salidas
.equ ME_NF,    0xA574           ; hasta que entrada llegan los grupos de la suma
.equ ME_2,     0xA575           ; (una mision de una suma y otro grupo) la columna de ese grupo + 1 (0 = no hay), y cuantas entradas tiene
.equ ME_2S,    0xA576
.equ ME_P,     0xA578           ; por grupo (8 cada uno): donde empieza ...
.equ ME_GS,    0xA580           ; ... cuantas entradas, que columna, y la suma de los de antes en los dos primeros ejemplos
.equ ME_GC,    0xA588
.equ ME_S0,    0xA590
.equ ME_S1,    0xA598
.equ ME_CO,    0xA5A0           ; multiplicadores
.equ ME_BS,    0xA5B0           ; la mejor: grupos, constante, y largo, columna y multiplicador de cada uno (26)
.equ ME_X,     0xA600           ; los ejemplos: 16 por entrada (6) ; y la salida
.equ ME_Y,     0xA660
.equ ME_LO,    0xA670           ; entre que valores tiene que caer la suma en cada ejemplo
.equ ME_HI,    0xA680
.equ ME_R,     0xA690           ; primera y ultima columna de cada (largo - 1) * 8 + donde empieza
.equ ME_RL,    0xA6B0
.equ ME_LI,    0xA6D0           ; por mision: 1 = sube siempre igual (una recta)
.equ ME_F,     0xA6E0           ; 1 = la instalada es otra grande ; 2 = no se puede usar ; y cual + 1 esta leida
.equ ME_FI,    0xA6E1
.equ ME_DS,    0xA800           ; que es cada columna: donde empieza << 16 | cuantas entradas << 12 | clase << 8 | mision (512)
.equ ME_SV,    0xAC00           ; (ov_arma) lo que estaba buscando lo de siempre: CA_REG (778), y sus entradas, ejemplos, reservados, P_MIS, MI_N
.equ ME_V,     0xC000           ; las columnas (16 cada una)
.equ ME_PAS,   400000000

me_empieza:                     ; (ov_num) TKN entradas
    LD r1, r0, TKN
    ST r1, r0, ME_N
    ST r0, r0, ME_K
    ST r0, r0, ME_Q
    ST r0, r0, ME_NO
    LI r1, str_me1
    CALL puts
    LD r1, r0, ME_N
    CALL putn
    LI r1, str_me2
    CALL puts
mee_l:
    LI r1, str_me3              ; "ejemplo "
    CALL puts
    LD r1, r0, ME_K
    ADDI r1, 1
    CALL putn
    LI r1, str_me4
    CALL puts
    CALL tk_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, mee_f
    CALL mg_numeros
    LD r2, r0, ME_N
    ADDI r2, 1
    SUB r1, r2
    JZ r1, mee_1
    LI r1, str_mgg
    CALL puts
    LD r1, r0, ME_N
    ADDI r1, 1
    CALL putn
    LI r1, str_mgd
    CALL puts
    JMP mee_l
mee_1:
    CALL me_agrega
    LD r1, r0, ME_K
    SEQI r1, 14
    JZ r1, mee_l
    JMP mee_b
mee_f:
    LD r1, r0, ME_K
    SLTI r1, 5
    JZ r1, mee_b
    LI r1, str_me5
    CALL puts
    JMP mee_l
mee_b:                          ; hay ejemplos: como se arma?
    LI r1, str_me6
    CALL puts
    CALL me_busca
    JZ r1, mee_s
    LD r1, r0, ME_K             ; con pocos, pide uno mas
    LD r2, r0, ME_N
    ADDI r2, 3
    SLT r1, r2
    LD r2, r0, ME_NO
    SLTI r2, 3
    AND r1, r2
    JZ r1, mee_no
    CALL me_elige
    LI r1, str_me7
    CALL puts
    CALL me_dice
    LI r1, str_me8
    CALL puts
    CALL tk_linea
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mg_numeros
    SEQI r1, 1
    JZ r1, mee_q
    LD r1, r0, MG_L             ; (la salida, al final de las entradas)
    CALL me_nuevo
    JMP mee_b
mee_q:
    LD r1, r0, ME_NO
    ADDI r1, 1
    ST r1, r0, ME_NO
    JMP mee_b
mee_no:
    LI r1, str_me9
    CALL puts
    JMP tk_fin
mee_s:                          ; si: la muestra, y pregunta
    LI r1, 0x79
    ST r1, r0, MG_NO
    ST r0, r0, MG_NO+1
    LI r1, str_mea
    CALL puts
    CALL mg_putd
    ST r0, r0, ME_H
    ST r0, r0, ME_NO
mee_p:
    CALL me_elige
    CALL mv_hace
    LI r1, str_pq1              ; "con "
    CALL puts
    CALL me_dice
    LI r1, str_mgk
    CALL puts
    LD r1, r0, MG_V
    CALL mg_putn
    LI r1, str_mgl
    CALL puts
    CALL tk_linea
    MOV r2, r1
    ADDI r2, 1
    JZ r2, tk_eof
    JZ r1, mee_h
    LD r1, r0, TKB
    ORI r1, 32
    SEQI r1, 115
    JNZ r1, mee_h
    CALL mg_numeros
    SEQI r1, 1
    JZ r1, mee_n
    LD r1, r0, MG_L
    LD r2, r0, MG_V
    SUB r2, r1
    JZ r2, mee_h
    LD r2, r0, ME_N
    SLTI r2, 4
    JNZ r2, oar_no
    CALL me_nuevo               ; no era: un ejemplo mas, y busca de nuevo
    JMP mee_b
mee_n:
    LD r1, r0, ME_NO
    ADDI r1, 1
    ST r1, r0, ME_NO
    JMP mee_t
mee_h:
    LD r1, r0, ME_H
    ADDI r1, 1
    ST r1, r0, ME_H
mee_t:
    LD r1, r0, ME_H
    SEQI r1, 3
    LI r2, str_mec
    JNZ r1, mee_u
    LD r1, r0, ME_H
    LD r2, r0, ME_NO
    ADD r1, r2
    SEQI r1, 5
    LI r2, str_med
    JZ r1, mee_p
mee_u:
    MOV r1, r2
    CALL puts
    LD r1, r0, MI_NOM           ; (ya lo dijo)
    JZ r1, mee_c
    LI r1, MI_NOM
    LI r2, MI_T
    CALL mi_seis
    JMP mee_g
mee_c:                          ; el nombre
    LI r1, str_mi10
    CALL puts
    CALL tk_linea
    ADDI r1, 1
    JZ r1, tk_eof
    CALL mi_lee
    JZ r1, mg_usa
    CALL mi_busca
    JZ r1, mee_g
    LD r2, r6, 7
    SHRI r2, 8
    JNZ r2, mee_g
    LI r1, str_mg6
    CALL puts
    JMP mee_c
mee_g:
    LI r1, MI_T
    LI r2, MG_NO
    CALL mi_seis
    CALL mg_guarda
    JMP mg_usa

ov_arma:                        ; (ov_duda) con 1 a 3 entradas, lo de siempre no la encontro: se arma con lo que ya sabe? si no, vuelve, y todo como estaba
    PUSH lr
    LD r1, r0, TK_K
    SLTI r1, 5
    JNZ r1, sal_x
    LI r1, CA_REG
    LI r2, ME_SV
    CALL mt_guardar
    LD r1, r0, TK_NT
    ST r1, r0, ME_SV+780
    LD r1, r0, P_MIS
    ST r1, r0, ME_SV+781
    LD r1, r0, MI_N
    ST r1, r0, ME_SV+782
    LD r1, r0, TK_NIN
    ST r1, r0, ME_SV+778
    ST r1, r0, ME_N
    LD r2, r0, TK_K
    ST r2, r0, ME_SV+779
    MOV r3, r2
    SLTI r3, 15
    JNZ r3, oar_1
    LI r2, 15
oar_1:
    ST r2, r0, ME_K
    LI r5, 0                    ; r5 = ejemplo, r6 = donde esta
    LI r6, MGEN+4
oar_e:
    LI r4, 0
oar_c:
    LD r1, r6, 0
    ADDI r6, 1
    MOV r2, r4
    SHLI r2, 4
    ADD r2, r5
    LD r3, r0, ME_N
    SUB r3, r4
    JZ r3, oar_y
    ST r1, r2, ME_X
    ADDI r4, 1
    JMP oar_c
oar_y:
    ST r1, r5, ME_Y
    ADDI r5, 1
    LD r1, r0, ME_K
    SUB r1, r5
    JNZ r1, oar_e
    ST r0, r0, ME_Q
    CALL me_busca
    JZ r1, oar_si
    CALL oar_v
    POP lr
    RET
oar_si:
    LI sp, 0x7FFF               ; (no vuelve)
    JMP mee_s
oar_v:                          ; todo como estaba
    PUSH lr
    LI r1, CA_REG
    LI r2, ME_SV
    CALL mt_volver
    LD r1, r0, ME_SV+778
    ST r1, r0, TK_NIN
    LD r1, r0, ME_SV+779
    ST r1, r0, TK_K
    LD r1, r0, ME_SV+780
    ST r1, r0, TK_NT
    LD r1, r0, ME_SV+781
    ST r1, r0, P_MIS
    LD r1, r0, ME_SV+782
    ST r1, r0, MI_N
    POP lr
    RET
oar_no:                         ; no era esa: la salida de MG_X es r1 ; un ejemplo mas, y a buscar de nuevo como siempre
    PUSH r1
    CALL oar_v
    POP r1
    ST r1, r0, TKN
    LI r1, MG_X
    LI r2, TKS
    CALL pq_tres
    CALL tk_agrega
    JMP tk_res

me_agrega:                      ; los numeros MG_L (las entradas y la salida): un ejemplo mas
    LD r5, r0, ME_K
    LD r4, r0, ME_N
    LD r1, r4, MG_L
    ST r1, r5, ME_Y
mea_l:
    ADDI r4, -1
    LD r1, r4, MG_L
    MOV r2, r4
    SHLI r2, 4
    ADD r2, r5
    ST r1, r2, ME_X
    JNZ r4, mea_l
    ADDI r5, 1
    ST r5, r0, ME_K
    RET
me_nuevo:                       ; las entradas MG_X dan r1: un ejemplo mas (si hay 14, se pisa el ultimo)
    PUSH lr
    PUSH r1
    LI r1, MG_X
    LI r2, MG_L
    LI r3, 8
    CALL copiar
    POP r1
    LD r4, r0, ME_N
    ST r1, r4, MG_L
    LD r1, r0, ME_K
    SEQI r1, 14
    LD r2, r0, ME_K
    SUB r2, r1
    ST r2, r0, ME_K
    CALL me_agrega
    POP lr
    RET
me_elige:                       ; entradas para preguntar -> MG_X: lo mayor de cada una, lo menor de cada una, y despues mezcladas
    LD r7, r0, ME_Q
    MOV r1, r7
    ADDI r1, 1
    ST r1, r0, ME_Q
    LD r5, r0, ME_N
mel_i:
    ADDI r5, -1                 ; r5 = entrada
    MOV r6, r5
    SHLI r6, 4
    ADDI r6, ME_X               ; r6 = sus valores
    LD r4, r0, ME_K
    MOV r1, r7
    SLTI r1, 2
    JZ r1, mel_m
    LD r3, r6, 0                ; r3 = el mayor (o el menor)
mel_l:
    ADDI r4, -1
    MOV r1, r6
    ADD r1, r4
    LD r1, r1, 0
    MOV r2, r3
    SLT r2, r1                  ; r2 = 1: r1 es mayor
    XOR r2, r7
    JZ r2, mel_n
    MOV r3, r1
mel_n:
    JNZ r4, mel_l
    JMP mel_p
mel_m:                          ; de otro ejemplo cada una
    MOV r1, r5                  ; (i * i * q + 3 * i + q)
    MUL r1, r5
    MUL r1, r7
    ADD r1, r5
    ADD r1, r5
    ADD r1, r5
    ADD r1, r7
    MOD r1, r4
    ADD r1, r6
    LD r3, r1, 0
mel_p:
    ST r3, r5, MG_X
    JNZ r5, mel_i
    RET
me_dice:                        ; escribe MG_X
    PUSH lr
    LI r9, 0
med_l:
    LD r1, r9, MG_X
    CALL putn
    ADDI r9, 1
    LD r1, r0, ME_N
    SUB r1, r9
    JZ r1, sal_x
    CALL putsp
    JMP med_l

; ---- las columnas ----------------------------------------------------------
me_cols:                        ; cada grupo seguido de 1 a 3 entradas, de cada manera
    PUSH lr
    ST r0, r0, ME_C
    ST r0, r0, MG_IN
    LI r1, 1
    ST r1, r0, ME_S
mco_s:
    LD r1, r0, ME_N
    LD r2, r0, ME_S
    SLT r1, r2
    JNZ r1, sal_x
    ST r0, r0, ME_I
mco_i:
    CALL me_lugar
    LD r1, r0, ME_C
    ST r1, r5, ME_R
    LI r1, 0                    ; clase 0: la entrada, o el producto
    LI r2, 0
    CALL me_una
    ST r0, r0, ME_M
mco_m:                          ; clase 1: una mision ; 2: una mision por la ultima ; 3: la primera por una mision
    LD r3, r0, ME_M
    MOV r4, r3
    SHLI r4, 4
    LD r1, r4, MI_DIR
    JZ r1, mco_n
    LD r1, r4, MI_DIR+7
    ANDI r1, 255
    LD r2, r0, ME_S
    SUB r2, r1
    JZ r2, mco_1
    SEQI r2, 1
    JZ r2, mco_n
    LI r1, 2
    MOV r2, r3
    CALL me_una
    LI r1, 3
    LD r2, r0, ME_M
    CALL me_una
    JMP mco_n
mco_1:
    LI r1, 1
    MOV r2, r3
    CALL me_una
mco_n:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_M
    SEQI r1, 16
    JZ r1, mco_m
    CALL me_lugar
    LD r1, r0, ME_C
    ST r1, r5, ME_RL
    LD r1, r0, ME_I
    ADDI r1, 1
    ST r1, r0, ME_I
    LD r2, r0, ME_S
    ADD r2, r1
    LD r1, r0, ME_N
    SLT r1, r2
    JZ r1, mco_i
    LD r1, r0, ME_S
    ADDI r1, 1
    ST r1, r0, ME_S
    SEQI r1, 4
    JZ r1, mco_s
    POP lr
    RET
me_lugar:                       ; -> r5 = (largo - 1) * 8 + donde empieza
    LD r5, r0, ME_S
    ADDI r5, -1
    SHLI r5, 3
    LD r1, r0, ME_I
    ADD r5, r1
    RET
me_una:                         ; la columna ME_C: clase r1, mision r2, del grupo ME_I, ME_S
    PUSH lr
    LD r5, r0, ME_C
    MOV r3, r5
    SEQI r3, 512
    JNZ r3, sal_x
    ST r1, r0, ME_KD
    MOV r3, r1
    SHLI r3, 8
    OR r3, r2
    LD r4, r0, ME_S
    SHLI r4, 12
    OR r3, r4
    LD r4, r0, ME_I
    SHLI r4, 16
    OR r3, r4
    ST r3, r5, ME_DS
    JZ r1, mun_0
    MOV r1, r2
    CALL me_pone
mun_0:
    ST r0, r0, ME_E
mun_e:                          ; cada ejemplo
    LD r9, r0, ME_I             ; r9 = la primera entrada, r10 = cuantas van en la cuenta, r11 = la que multiplica (o 16)
    LD r10, r0, ME_S
    LD r1, r0, ME_KD
    JZ r1, mun_p
    LI r11, 16
    ADDI r1, -1
    JZ r1, mun_a
    ADDI r10, -1
    MOV r11, r9
    ADD r11, r10
    ADDI r1, -1
    JZ r1, mun_a
    MOV r11, r9
    ADDI r9, 1
mun_a:                          ; sus entradas
    LI r4, 0
mun_b:
    MOV r1, r9
    ADD r1, r4
    SHLI r1, 4
    LD r2, r0, ME_E
    ADD r1, r2
    LD r1, r1, ME_X
    ST r1, r4, PQ_X
    ADDI r4, 1
    MOV r1, r4
    SUB r1, r10
    JNZ r1, mun_b
    PUSH r11
    CALL me_corre
    POP r11
    MOV r2, r11
    SEQI r2, 16
    JNZ r2, mun_w
    LI r10, 1
    MOV r9, r11
    JMP mun_q
mun_p:
    LI r1, 1
mun_q:                          ; r1 por las r10 entradas que siguen a r9
    MOV r2, r9
    SHLI r2, 4
    LD r3, r0, ME_E
    ADD r2, r3
    LD r2, r2, ME_X
    MUL r1, r2
    ADDI r9, 1
    ADDI r10, -1
    JNZ r10, mun_q
mun_w:
    LD r2, r0, ME_C
    SHLI r2, 4
    LD r3, r0, ME_E
    ADD r2, r3
    ST r1, r2, ME_V
    ADDI r3, 1
    ST r3, r0, ME_E
    LD r1, r0, ME_K
    SUB r1, r3
    JNZ r1, mun_e
    LD r1, r0, ME_C
    ADDI r1, 1
    ST r1, r0, ME_C
    POP lr
    RET

; ---- la busqueda -------------------------------------------------------------
me_busca:                       ; -> r1 = 0: la encontro (la cuenta en MG_S, ya leida)
    PUSH lr
    LI r4, 0                    ; las que se arruinaron en el disco, afuera
    ST r0, r0, ME_FI
mbu_s:
    PUSH r4
    MOV r6, r4
    SHLI r6, 4
    ADDI r6, MI_DIR
    ST r4, r0, MI_N
    LD r1, r6, 0
    JZ r1, mbu_t
    CALL mg_sirve
mbu_t:
    POP r4
    ADDI r4, 1
    MOV r1, r4
    SEQI r1, 16
    JZ r1, mbu_s
    CALL me_rectas
    CALL me_cols
    LD r1, r0, CLOCK
    LIW r2, ME_PAS
    ADD r1, r2
    ST r1, r0, ME_TO
    LD r4, r0, ME_K             ; cuanto cambian las salidas (en bits)
    LD r2, r0, ME_Y
    MOV r3, r2
mbu_y:
    ADDI r4, -1
    LD r1, r4, ME_Y
    MOV r5, r1
    SLT r5, r2
    JZ r5, mbu_1
    MOV r2, r1
mbu_1:
    MOV r5, r3
    SLT r5, r1
    JZ r5, mbu_2
    MOV r3, r1
mbu_2:
    JNZ r4, mbu_y
    SUB r3, r2
    MOV r1, r3
    CALL cr_bits
    ST r1, r0, ME_YB
    ST r0, r0, ME_NG
    ST r0, r0, ME_OU
    ST r0, r0, ME_KT
    LI r1, 9999
    ST r1, r0, ME_CB
    LI r4, 8
mbu_c:
    ADDI r4, -1
    LI r1, 1
    ST r1, r4, ME_CO
    JNZ r4, mbu_c
    LD r1, r0, ME_N
    ST r1, r0, ME_NF
    ST r0, r0, ME_2
    ST r0, r0, ME_PA            ; 0: una suma ; si lleva una constante, la primera que aparezca, si no hay una sin
    CALL me_todas
    JZ r1, mbu_ok
    LD r1, r0, ME_CB
    SEQI r1, 9999
    JZ r1, mbu_b
    LI r1, 2                    ; 2: una mision de una suma
    ST r1, r0, ME_PA
    ST r0, r0, ME_M
mbu_m:
    LD r1, r0, ME_M
    MOV r4, r1
    SHLI r4, 4
    LD r2, r4, MI_DIR
    JZ r2, mbu_n
    LD r2, r4, MI_DIR+7
    ANDI r2, 255
    SEQI r2, 1
    JZ r2, mbu_n
    CALL me_vuelta
    JNZ r1, mbu_n
    CALL me_todas
    JZ r1, mbu_o
mbu_n:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_M
    SEQI r1, 16
    JZ r1, mbu_m
    CALL me_dos                 ; una mision de dos grupos
    JZ r1, mbu_ok
    CALL me_sumay               ; una mision de una suma y otro grupo
    JZ r1, mbu_ok
    LI r1, 1                    ; 1: con multiplicadores: la mas barata
    ST r1, r0, ME_PA
    LD r1, r0, ME_N
    SLTI r1, 4
    JZ r1, mbu_g
    CALL me_pares               ; (con pocas entradas: las partes pueden usar las mismas)
mbu_g:
    LD r1, r0, ME_N
    ST r1, r0, ME_NF
    CALL me_todas
    LD r1, r0, ME_CB
    SEQI r1, 9999
    JNZ r1, sal_1
    JMP mbu_b
mbu_o:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_OU
    JMP mbu_ok
mbu_b:                          ; la mejor de las que tienen multiplicadores
    LI r1, ME_BS
    LI r2, ME_NG
    LI r3, 1
    CALL copiar
    LD r1, r0, ME_BS+1
    ST r1, r0, ME_KT
    LI r1, ME_BS+2
    LI r2, ME_GS
    LI r3, 16
    CALL copiar
    LI r1, ME_BS+18
    LI r2, ME_CO
    LI r3, 8
    CALL copiar
mbu_ok:
    CALL me_texto
    ST r0, r0, MG_NO            ; (sin nombre todavia)
    CALL mc_compila
    JNZ r1, sal_x
    ST r0, r0, ME_E             ; y da todos los ejemplos?
mbu_v:
    LD r5, r0, ME_N
mbu_x:
    ADDI r5, -1
    MOV r2, r5
    SHLI r2, 4
    LD r1, r0, ME_E
    ADD r2, r1
    LD r1, r2, ME_X
    ST r1, r5, MG_X
    JNZ r5, mbu_x
    CALL mv_hace
    LD r3, r0, ME_E
    LD r2, r3, ME_Y
    SUB r1, r2
    JNZ r1, sal_1
    ADDI r3, 1
    ST r3, r0, ME_E
    LD r1, r0, ME_K
    SUB r1, r3
    JNZ r1, mbu_v
    JMP sal_0

me_pone:                        ; instala la mision r1, chica o grande
    MOV r4, r1
    SHLI r4, 4
    LD r2, r4, MI_DIR+7
    SHRI r2, 8
    ST r2, r0, ME_F
    JZ r2, mg_pone
    ADDI r1, 1
    LD r2, r0, ME_FI
    SUB r2, r1
    JZ r2, ovp_r
    ST r1, r0, ME_FI
    PUSH lr
    ADDI r1, -1
    ST r1, r0, MI_N
    LI r1, 1
    CALL mi_datos
    LI r1, MI_BUF
    LI r2, MG_S
    LI r3, 128
    CALL copiar
    ST r0, r0, MG_NO
    CALL mc_compila
    JZ r1, sal_x
    LI r1, 2
    ST r1, r0, ME_F
    ST r0, r0, ME_FI
    POP lr
    RET
me_corre:                       ; lo que da, con PQ_X -> r1
    LD r1, r0, ME_F
    JZ r1, mg_corre
    SEQI r1, 2
    JNZ r1, mco_0
    LD r1, r0, PQ_X
    ST r1, r0, MG_X
    LD r1, r0, PQ_X+1
    ST r1, r0, MG_X+1
    LD r1, r0, PQ_X+2
    ST r1, r0, MG_X+2
    JMP mv_hace
mco_0:
    LI r1, 0
    RET
me_rectas:                      ; cada mision: sube siempre igual? -> ME_LI
    PUSH lr
    ST r0, r0, ME_M
mrt_m:
    LD r1, r0, ME_M
    ST r0, r1, ME_LI
    MOV r4, r1
    SHLI r4, 4
    LD r2, r4, MI_DIR
    JZ r2, mrt_n
    LD r2, r4, MI_DIR+7
    ANDI r2, 255
    ST r2, r0, ME_S
    SLTI r2, 4
    JZ r2, mrt_n
    CALL me_pone
    LI r1, 3
    CALL mrt_f
    ST r1, r0, ME_CB            ; lo que da con 3 3 3
    ST r0, r0, ME_KT            ; la suma de lo que sube cada entrada
    ST r0, r0, ME_I
mrt_i:
    LI r1, 1
    CALL mrt_d
    LD r2, r0, ME_KT
    ADD r2, r1
    ST r2, r0, ME_KT
    ST r1, r0, ME_YB
    LI r1, 7
    CALL mrt_e
    JNZ r1, mrt_n
    LI r1, 40
    CALL mrt_e
    JNZ r1, mrt_n
    LI r1, 300
    CALL mrt_e
    JNZ r1, mrt_n
    LD r1, r0, ME_I
    ADDI r1, 1
    ST r1, r0, ME_I
    LD r2, r0, ME_S
    SUB r1, r2
    JNZ r1, mrt_i
    LI r1, 4                    ; y todas a la vez
    CALL mrt_f
    LD r2, r0, ME_CB
    SUB r1, r2
    LD r2, r0, ME_KT
    SUB r1, r2
    JNZ r1, mrt_n
    LI r1, 1
    LD r2, r0, ME_M
    ST r1, r2, ME_LI
mrt_n:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_M
    SEQI r1, 16
    JZ r1, mrt_m
    POP lr
    RET
mrt_f:                          ; lo que da con todas las entradas en r1
    ST r1, r0, PQ_X
    ST r1, r0, PQ_X+1
    ST r1, r0, PQ_X+2
    JMP me_corre
mrt_d:                          ; cuanto sube si la entrada ME_I sube r1
    PUSH lr
    LI r2, 3
    ST r2, r0, PQ_X
    ST r2, r0, PQ_X+1
    ST r2, r0, PQ_X+2
    ADD r1, r2
    LD r2, r0, ME_I
    ST r1, r2, PQ_X
    CALL me_corre
    LD r2, r0, ME_CB
    SUB r1, r2
    POP lr
    RET
mrt_e:                          ; con r1 sube r1 veces lo de una? -> r1 = 0
    PUSH lr
    PUSH r1
    CALL mrt_d
    POP r2
    LD r3, r0, ME_YB
    MUL r2, r3
    SUB r1, r2
    POP lr
    RET
me_rara:                        ; con 1 a 3 entradas (lo de siempre encuentra las rectas): usa alguna mision que no sea una recta? -> r1 = 0 si, o si son mas entradas ;
    LD r1, r0, ME_N             ;    usa r1 .. r4
    SLTI r1, 4
    JZ r1, mra_0
    LD r4, r0, ME_NG
mra_l:
    JZ r4, mra_o
    ADDI r4, -1
    LD r1, r4, ME_GC
    LD r1, r1, ME_DS
    MOV r2, r1
    SHRI r2, 8
    ANDI r2, 15
    JZ r2, mra_l
    ANDI r1, 255
    LD r1, r1, ME_LI
    JNZ r1, mra_l
mra_0:
    LI r1, 0
    RET
mra_o:                          ; (la de afuera)
    LD r1, r0, ME_PA
    SEQI r1, 2
    JZ r1, mra_1
    LD r1, r0, ME_M
    LD r1, r1, ME_LI
    RET
mra_1:
    LI r1, 1
    RET

me_todas:                       ; todas las maneras de partir las entradas y de elegir cada columna -> r1 = 0 si una vale (ME_PA 0 y 2)
    ST r0, r0, ME_LV
    ST r0, r0, ME_P
    ST r0, r0, ME_S0
    ST r0, r0, ME_S1
me_rec:                         ; el grupo ME_LV
    PUSH lr
    LD r1, r0, CLOCK
    LD r2, r0, ME_TO
    SLT r1, r2
    JZ r1, sal_1
    LI r6, 3                    ; de los grupos mas largos a los mas cortos
mre_s:
    LD r7, r0, ME_LV
    LD r5, r7, ME_P
    MOV r1, r5
    ADD r1, r6
    LD r2, r0, ME_NF
    SLT r2, r1
    JNZ r2, mre_n
    ST r6, r7, ME_GS
    MOV r4, r6
    ADDI r4, -1
    SHLI r4, 3
    ADD r4, r5
    LD r8, r4, ME_R
    LD r9, r4, ME_RL            ; r8 = columna, r9 = hasta
    LD r2, r0, ME_NF
    SUB r1, r2
    JZ r1, mre_h
mre_c:                          ; faltan entradas: el grupo que sigue
    MOV r1, r8
    SUB r1, r9
    JZ r1, mre_n
    LD r7, r0, ME_LV
    ST r8, r7, ME_GC
    MOV r2, r8
    SHLI r2, 4
    LD r1, r7, ME_S0
    LD r3, r2, ME_V
    ADD r1, r3
    ST r1, r7, ME_S0+1
    LD r1, r7, ME_S1
    LD r3, r2, ME_V+1
    ADD r1, r3
    ST r1, r7, ME_S1+1
    LD r1, r7, ME_P
    ADD r1, r6
    ST r1, r7, ME_P+1
    ADDI r7, 1
    ST r7, r0, ME_LV
    PUSH r6
    PUSH r8
    PUSH r9
    CALL me_rec
    POP r9
    POP r8
    POP r6
    LD r7, r0, ME_LV
    ADDI r7, -1
    ST r7, r0, ME_LV
    JZ r1, sal_x
    ADDI r8, 1
    JMP mre_c
mre_h:                          ; con este grupo se terminan las entradas: vale?
    LD r1, r0, ME_PA
    SEQI r1, 1
    JNZ r1, mre_m
    LD r10, r7, ME_S0
    LD r11, r7, ME_S1
    LD r1, r0, ME_PA
    JNZ r1, mre_i
    LD r12, r0, ME_Y            ; suma: lo que se separan los dos primeros ejemplos
    LD r13, r0, ME_Y+1
    SUB r12, r13
    SUB r12, r10
    ADD r12, r11                ; tiene que ser V0 - V1
mre_a:
    MOV r1, r8
    SUB r1, r9
    JZ r1, mre_n
    MOV r2, r8
    SHLI r2, 4
    LD r1, r2, ME_V
    LD r3, r2, ME_V+1
    SUB r1, r3
    SUB r1, r12
    JZ r1, mre_v
mre_b:
    ADDI r8, 1
    JMP mre_a
mre_i:                          ; una mision de la suma: entre LO y HI
    LD r12, r0, ME_LO
    LD r13, r0, ME_HI
    SUB r13, r12
    SUB r12, r10
mre_j:
    MOV r1, r8
    SUB r1, r9
    JZ r1, mre_n
    MOV r2, r8
    SHLI r2, 4
    LD r1, r2, ME_V
    SUB r1, r12
    MOV r3, r13
    SLT r3, r1
    JZ r3, mre_v
    ADDI r8, 1
    JMP mre_j
mre_v:                          ; todos los ejemplos
    ST r8, r7, ME_GC
    PUSH r6
    PUSH r7
    PUSH r8
    PUSH r9
    PUSH r12
    PUSH r13
    CALL me_vale
    POP r13
    POP r12
    POP r9
    POP r8
    POP r7
    POP r6
    JNZ r1, mre_w
    CALL me_rara
    JNZ r1, mre_w
    LD r1, r0, ME_PA
    JNZ r1, sal_0
    LD r1, r0, ME_KT
    JZ r1, sal_0
    LD r1, r0, ME_CB            ; (con una constante: queda anotada la primera, y sigue)
    SEQI r1, 9999
    JZ r1, mre_b
    ST r0, r0, ME_CB
    PUSH r6
    PUSH r7
    LI r1, ME_NG
    LI r2, ME_BS
    LI r3, 1
    CALL copiar
    LD r1, r0, ME_KT
    ST r1, r0, ME_BS+1
    LI r1, ME_GS
    LI r2, ME_BS+2
    LI r3, 16
    CALL copiar
    LI r1, ME_CO
    LI r2, ME_BS+18
    LI r3, 8
    CALL copiar
    POP r7
    POP r6
    JMP mre_b
mre_w:
    LD r1, r0, ME_PA
    JZ r1, mre_b
    ADDI r8, 1
    JMP mre_j
mre_m:                          ; con multiplicadores: la eliminacion
    MOV r1, r8
    SUB r1, r9
    JZ r1, mre_n
    ST r8, r7, ME_GC
    PUSH r6
    PUSH r7
    PUSH r8
    PUSH r9
    CALL me_elim
    POP r9
    POP r8
    POP r7
    POP r6
    ADDI r8, 1
    JMP mre_m
mre_n:
    ADDI r6, -1
    JNZ r6, mre_s
    JMP sal_1

me_vale:                        ; los grupos 0 .. ME_LV con las columnas ME_GC: la suma da todos los ejemplos? (ME_PA 0: mas una constante ; 2: entre LO y HI) -> r1 = 0
    LD r9, r0, ME_LV
    ADDI r9, 1
    ST r9, r0, ME_NG
    LI r8, 0                    ; r8 = ejemplo
mva_e:
    LI r5, 0
    MOV r4, r9
mva_g:
    ADDI r4, -1
    LD r2, r4, ME_GC
    SHLI r2, 4
    ADD r2, r8
    LD r2, r2, ME_V
    ADD r5, r2
    JNZ r4, mva_g
    LD r1, r0, ME_PA
    JNZ r1, mva_i
    LD r1, r8, ME_Y
    SUB r1, r5
    JNZ r8, mva_1
    ST r1, r0, ME_KT
mva_1:
    LD r2, r0, ME_KT
    SUB r1, r2
    JNZ r1, mva_n
    JMP mva_s
mva_i:
    LD r2, r8, ME_LO
    SUB r5, r2
    LD r3, r8, ME_HI
    SUB r3, r2
    SLT r3, r5
    JNZ r3, mva_n
mva_s:
    ADDI r8, 1
    LD r1, r0, ME_K
    SUB r1, r8
    JNZ r1, mva_e
    LI r1, 0
    RET
mva_n:
    LI r1, 1
    RET

me_elim:                        ; los grupos 0 .. ME_LV: la salida es una suma con multiplicadores? la mas barata queda en ME_BS
    PUSH lr
    LD r6, r0, ME_LV
    ADDI r6, 1
    LD r1, r0, ME_K             ; (sobran 2 ejemplos o mas)
    ADDI r1, -2
    SLT r1, r6
    JNZ r1, sal_x
    LD r1, r0, ME_K
    ADDI r1, -3
    SLT r1, r6
    JNZ r1, sal_x
    ST r6, r0, CR_M
    LI r1, ME_Y
    ST r1, r6, CR_PT
mem_p:
    ADDI r6, -1
    LD r1, r6, ME_GC
    SHLI r1, 4
    LI r2, ME_V
    ADD r1, r2
    ST r1, r6, CR_PT
    JNZ r6, mem_p
    LD r1, r0, ME_K
    ST r1, r0, CR_K
    LI r1, 255
    ST r1, r0, CR_H1
    ST r1, r0, CR_H2
    CALL cr_elim
    JNZ r1, sal_x
    LD r1, r0, CR_NB
    LD r2, r0, CR_M
    SUB r1, r2
    JNZ r1, sal_x
    CALL cr_res
    JNZ r1, sal_x
    LD r1, r0, CR_KT            ; lo que cuesta decirla
    CALL me_mide
    MOV r8, r1
    ADDI r8, 13
    LD r7, r0, CR_M
mem_c:
    ADDI r7, -1
    LD r1, r7, CR_MU
    JZ r1, sal_x
    CALL me_mide
    SHLI r1, 1
    ADD r8, r1
    LD r1, r7, CR_MU
    MOV r2, r1
    MUL r1, r2
    SEQI r1, 1
    JNZ r1, mem_d               ; (1 o -1)
    LD r1, r7, ME_GC
    LD r1, r1, ME_DS
    MOV r2, r1
    SHRI r2, 8
    ANDI r2, 15
    JZ r2, mem_d
    ANDI r1, 255
    LD r1, r1, ME_LI
    JNZ r1, sal_x
mem_d:
    JNZ r7, mem_c
    LD r1, r0, CR_M
    ST r1, r0, ME_NG
    CALL me_rara
    JNZ r1, sal_x
    LD r1, r0, ME_K             ; contra lo que dicen los ejemplos
    LD r2, r0, ME_YB
    MUL r1, r2
    MOV r2, r8
    ADDI r2, 10
    SLT r1, r2
    JNZ r1, sal_x
    LD r2, r0, ME_CB
    MOV r1, r8
    SLT r1, r2
    JZ r1, sal_x
    ST r8, r0, ME_CB
    LD r1, r0, CR_M
    ST r1, r0, ME_BS
    LD r1, r0, CR_KT
    ST r1, r0, ME_BS+1
    LI r1, ME_GS
    LI r2, ME_BS+2
    LI r3, 16
    CALL copiar
    LI r1, CR_MU
    LI r2, ME_BS+18
    LI r3, 8
    CALL copiar
    POP lr
    RET
me_mide:                        ; r1 = un numero con signo -> r1 = bits (1: 0 ; 0: 0)
    MOV r2, r1
    SHRI r2, 31
    JZ r2, mmi_1
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
    PUSH lr
    CALL cr_bits
    ADDI r1, 1
    POP lr
    RET
mmi_1:
    SHRI r1, 1
    JMP cr_bits

me_dos:                         ; una mision de dos grupos: y = m(uno, otro) -> r1 = 0 si hay
    PUSH lr
    ST r0, r0, ME_M
mdo_m:
    LD r1, r0, ME_M
    MOV r4, r1
    SHLI r4, 4
    LD r2, r4, MI_DIR
    JZ r2, mdo_n
    LD r2, r4, MI_DIR+7
    ANDI r2, 255
    SEQI r2, 2
    JZ r2, mdo_n
    CALL me_pone
    LI r6, 3                    ; r6 = entradas del primero
mdo_s:
    LD r5, r0, ME_N
    SUB r5, r6                  ; r5 = las del otro: de 1 a 3
    MOV r1, r5
    ADDI r1, -1
    SLTI r1, 3
    JZ r1, mdo_t
    ST r6, r0, ME_GS
    ST r5, r0, ME_GS+1
    MOV r4, r6
    ADDI r4, -1
    SHLI r4, 3
    LD r8, r4, ME_R
    LD r9, r4, ME_RL            ; r8, r9: columnas del primero
mdo_a:
    MOV r1, r8
    SUB r1, r9
    JZ r1, mdo_t
    MOV r4, r5
    ADDI r4, -1
    SHLI r4, 3
    ADD r4, r6
    LD r10, r4, ME_R
    LD r11, r4, ME_RL           ; r10, r11: las del otro
mdo_b:
    MOV r1, r10
    SUB r1, r11
    JZ r1, mdo_c
    ST r8, r0, ME_GC
    ST r10, r0, ME_GC+1
    PUSH r5
    PUSH r6
    PUSH r8
    PUSH r9
    PUSH r10
    PUSH r11
    CALL me_dosv
    POP r11
    POP r10
    POP r9
    POP r8
    POP r6
    POP r5
    JNZ r1, mdo_x
    LI r1, 2
    ST r1, r0, ME_NG
    CALL me_rara
    JZ r1, mdo_si
mdo_x:
    ADDI r10, 1
    JMP mdo_b
mdo_c:
    ADDI r8, 1
    JMP mdo_a
mdo_t:
    ADDI r6, -1
    JNZ r6, mdo_s
mdo_n:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_M
    SEQI r1, 16
    JZ r1, mdo_m
    JMP sal_1
mdo_si:
    LD r1, r0, ME_M
    ADDI r1, 257
    ST r1, r0, ME_OU
    LI r1, 2
    ST r1, r0, ME_NG
    JMP sal_0
me_dosv:                        ; la instalada, con las columnas ME_GC y ME_GC+1, da todos los ejemplos? -> r1 = 0
    PUSH lr
    ST r0, r0, ME_E
mdv_e:
    LD r3, r0, ME_E
    LD r1, r0, ME_GC
    SHLI r1, 4
    ADD r1, r3
    LD r1, r1, ME_V
    ST r1, r0, PQ_X
    LD r1, r0, ME_GC+1
    SHLI r1, 4
    ADD r1, r3
    LD r1, r1, ME_V
    ST r1, r0, PQ_X+1
    CALL me_corre
    LD r3, r0, ME_E
    LD r2, r3, ME_Y
    SUB r1, r2
    JNZ r1, sal_x
    ADDI r3, 1
    ST r3, r0, ME_E
    LD r1, r0, ME_K
    SUB r1, r3
    JNZ r1, mdv_e
    POP lr
    RET

me_pares:                       ; la salida es una suma, con multiplicadores, de dos columnas cualesquiera que usan todas las entradas? la mas barata queda en ME_BS
    PUSH lr
    LI r1, 1
    ST r1, r0, ME_LV
    ST r0, r0, ME_GC
mpa_a:
    LD r8, r0, ME_GC
    CALL mpa_m
    MOV r9, r5
    ADDI r8, 1
mpa_b:
    MOV r1, r8
    LD r2, r0, ME_C
    SLT r1, r2
    JZ r1, mpa_n
    CALL mpa_m
    OR r5, r9
    LI r1, 1
    LD r2, r0, ME_N
    SHL r1, r2
    ADDI r1, -1
    SUB r1, r5
    JNZ r1, mpa_s
    ST r8, r0, ME_GC+1
    PUSH r9
    CALL me_elim
    POP r9
    LD r8, r0, ME_GC+1
mpa_s:
    ADDI r8, 1
    JMP mpa_b
mpa_n:
    LD r1, r0, CLOCK
    LD r2, r0, ME_TO
    SLT r1, r2
    JZ r1, sal_x
    LD r1, r0, ME_GC
    ADDI r1, 1
    ST r1, r0, ME_GC
    LD r2, r0, ME_C
    SLT r1, r2
    JNZ r1, mpa_a
    POP lr
    RET
mpa_m:                          ; -> r5 = las entradas que usa la columna r8 (bits)
    LD r1, r8, ME_DS
    MOV r2, r1
    SHRI r2, 12
    ANDI r2, 15
    LI r5, 1
    SHL r5, r2
    ADDI r5, -1
    SHRI r1, 16
    SHL r5, r1
    RET

me_sumay:                       ; y = m(una suma, otro grupo) -> r1 = 0 si hay
    PUSH lr
    ST r0, r0, ME_M
msy_m:
    LD r1, r0, ME_M
    SHLI r1, 4
    LD r2, r1, MI_DIR
    JZ r2, msy_n
    LD r2, r1, MI_DIR+7
    ANDI r2, 255
    SEQI r2, 2
    JZ r2, msy_n
    LI r1, 3
    ST r1, r0, ME_2S
msy_s:
    LD r1, r0, ME_N             ; quedan 2 entradas o mas para la suma
    LD r2, r0, ME_2S
    SUB r1, r2
    MOV r2, r1
    ADDI r2, -2
    SHRI r2, 31
    JNZ r2, msy_t
    ST r1, r0, ME_NF
    CALL msy_r
    LD r1, r4, ME_R
    ADDI r1, 1
    ST r1, r0, ME_2
msy_c:
    CALL msy_r
    LD r1, r4, ME_RL
    LD r2, r0, ME_2
    SLT r1, r2
    JNZ r1, msy_t
    LD r1, r0, CLOCK
    LD r2, r0, ME_TO
    SLT r1, r2
    JZ r1, sal_1
    LD r1, r0, ME_M
    CALL me_vuelta
    JNZ r1, msy_u
    CALL me_todas
    JZ r1, msy_si
msy_u:
    LD r1, r0, ME_2
    ADDI r1, 1
    ST r1, r0, ME_2
    JMP msy_c
msy_t:
    LD r1, r0, ME_2S
    ADDI r1, -1
    ST r1, r0, ME_2S
    JNZ r1, msy_s
msy_n:
    LD r1, r0, ME_M
    ADDI r1, 1
    ST r1, r0, ME_M
    SEQI r1, 16
    JZ r1, msy_m
    ST r0, r0, ME_2
    JMP sal_1
msy_r:                          ; -> r4 = el lugar en ME_R del ultimo grupo
    LD r4, r0, ME_2S
    ADDI r4, -1
    SHLI r4, 3
    LD r1, r0, ME_NF
    ADD r4, r1
    RET
msy_si:                         ; el otro grupo, al final
    LD r3, r0, ME_NG
    LD r1, r0, ME_2
    ADDI r1, -1
    ST r1, r3, ME_GC
    LD r1, r0, ME_2S
    ST r1, r3, ME_GS
    ADDI r3, 1
    ST r3, r0, ME_NG
    LD r1, r0, ME_M
    ADDI r1, 257
    ST r1, r0, ME_OU
    ST r0, r0, ME_2
    JMP sal_0

me_vuelta:                      ; la mision r1 (si una entrada crece, nunca baja): entre que valores tiene que estar para dar cada salida -> ME_LO, ME_HI ; r1 = 0 si puede
    PUSH lr
    CALL me_pone
    ST r0, r0, ME_E
    ST r0, r0, ME_KD            ; (bits que dicen los ejemplos)
mvu_e:
    LD r4, r0, ME_E
    LD r1, r0, ME_2             ; (de dos entradas: la otra es esa columna)
    JZ r1, mvu_1
    ADDI r1, -1
    SHLI r1, 4
    ADD r1, r4
    LD r1, r1, ME_V
    ST r1, r0, PQ_X+1
mvu_1:
    LD r1, r4, ME_Y
    CALL me_primero
    LD r4, r0, ME_E
    ST r1, r4, ME_LO
    ST r1, r0, PQ_X
    CALL me_corre               ; (justo esa?)
    LD r4, r0, ME_E
    LD r2, r4, ME_Y
    SUB r1, r2
    JNZ r1, sal_x
    LD r1, r4, ME_Y
    ADDI r1, 1
    CALL me_primero
    LD r4, r0, ME_E
    ADDI r1, -1
    ST r1, r4, ME_HI
    LD r2, r4, ME_LO
    SUB r1, r2
    CALL cr_bits
    LD r2, r0, ME_YB
    SUB r2, r1
    LD r1, r0, ME_KD
    ADD r1, r2
    ST r1, r0, ME_KD
    LD r4, r0, ME_E
    ADDI r4, 1
    ST r4, r0, ME_E
    LD r1, r0, ME_K
    SUB r1, r4
    JNZ r1, mvu_e
    LD r1, r0, ME_KD            ; (alcanza para no ser casualidad)
    SLTI r1, 35
    POP lr
    RET
me_primero:                     ; r1 = una salida -> r1 = la primera entrada (hasta 65535) en que la instalada llega a eso
    PUSH lr
    PUSH r1
    LI r5, 0                    ; r5 = la respuesta, de a un bit
    LI r6, 32768
mfv_l:
    LD r7, sp, 0
    PUSH r5
    PUSH r6
    MOV r1, r5
    ADD r1, r6
    ADDI r1, -1
    ST r1, r0, PQ_X
    PUSH r7
    CALL me_corre
    POP r7
    POP r6
    POP r5
    SLT r1, r7                  ; todavia no llega: la respuesta es mayor
    JZ r1, mfv_n
    ADD r5, r6
mfv_n:
    SHRI r6, 1
    JNZ r6, mfv_l
    POP r1
    MOV r1, r5
    POP lr
    RET

; ---- escribir la cuenta ----------------------------------------------------------
me_texto:                       ; la que se encontro -> MG_S
    PUSH lr
    LI r1, MG_S
    ST r1, r0, ME_W
    LD r2, r0, ME_OU
    JZ r2, mte_0
    ANDI r2, 255
    ADDI r2, -1
    CALL me_nom
    LI r1, 40
    CALL me_let
mte_0:
    ST r0, r0, ME_LV            ; grupo
mte_g:
    LD r7, r0, ME_LV
    LD r1, r0, ME_OU
    SHRI r1, 8
    JZ r1, mte_1
    LD r1, r0, ME_NG            ; (la mision de afuera tiene dos entradas: la segunda es el ultimo grupo)
    ADDI r1, -1
    SUB r1, r7
    JNZ r1, mte_1
    LI r1, 44
    CALL me_let
    LI r1, 32
    CALL me_let
    JMP mte_2
mte_1:
    LD r1, r7, ME_CO
    CALL me_sig
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, mte_2
    CALL me_num
    LI r1, 42
    CALL me_let
mte_2:                          ; que es
    LD r7, r0, ME_LV
    LD r1, r7, ME_GC
    LD r8, r1, ME_DS
    MOV r9, r8
    SHRI r9, 16
    MOV r10, r8
    SHRI r10, 12
    ANDI r10, 15
    ANDI r8, 4095
    MOV r2, r8
    SHRI r2, 8
    JZ r2, mte_p
    SEQI r2, 3
    JZ r2, mte_3
    CALL mte_l                  ; (la primera por una mision)
    LI r1, 42
    CALL me_let
mte_3:
    MOV r2, r8
    ANDI r2, 255
    CALL me_nom
    LI r1, 40
    CALL me_let
    MOV r2, r8
    SHRI r2, 8
    SEQI r2, 2
    SUB r10, r2                 ; r10 = las que van adentro
mte_4:
    CALL mte_l
    JZ r10, mte_5
    LI r1, 44
    CALL me_let
    LI r1, 32
    CALL me_let
    JMP mte_4
mte_5:
    LI r1, 41
    CALL me_let
    SHRI r8, 8
    SEQI r8, 2
    JZ r8, mte_n
    LI r1, 42
    CALL me_let
    LI r10, 1
    CALL mte_l
    JMP mte_n
mte_p:                          ; entradas multiplicadas
    CALL mte_l
    JZ r10, mte_n
    LI r1, 42
    CALL me_let
    JMP mte_p
mte_l:                          ; la entrada r9, que pasa a la que sigue ; una menos en r10
    MOV r1, r9
    ADDI r1, 97
    ADDI r9, 1
    ADDI r10, -1
    JMP me_let
mte_n:
    LD r7, r0, ME_LV
    ADDI r7, 1
    ST r7, r0, ME_LV
    LD r1, r0, ME_NG
    SUB r1, r7
    JNZ r1, mte_g
    LD r1, r0, ME_OU            ; la constante, o el ) que cierra
    JZ r1, mte_k
    LI r1, 41
    CALL me_let
    POP lr
    RET
mte_k:
    LD r1, r0, ME_KT
    JZ r1, sal_x
    CALL me_sig
    CALL me_num
    POP lr
    RET
me_sig:                         ; r1 = un numero con signo: escribe " + ", " - " (o nada, o "-", si es lo primero) -> r1 = el numero sin signo
    PUSH lr
    MOV r5, r1
    SHRI r5, 31                 ; r5 = 1: menos
    JZ r5, msi_1
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
msi_1:
    PUSH r1
    LD r2, r0, ME_LV
    JNZ r2, msi_2
    JZ r5, msi_3
    LI r1, 45
    CALL me_let
    JMP msi_3
msi_2:
    LI r1, 32
    CALL me_let
    MOV r1, r5
    SHLI r1, 1
    ADDI r1, 43
    CALL me_let
    LI r1, 32
    CALL me_let
msi_3:
    POP r1
    POP lr
    RET
me_let:                         ; r1 = una letra mas ; usa r2
    LD r2, r0, ME_W
    ST r1, r2, 0
    ST r0, r2, 1
    ADDI r2, 1
    ST r2, r0, ME_W
    RET
me_num:                         ; r1 = un numero, en decimal ; usa r1 .. r4
    PUSH lr
    LI r4, 0
mnu_l:
    MOV r2, r1
    MODI r2, 10
    ADDI r2, 48
    PUSH r2
    ADDI r4, 1
    DIVI r1, 10
    JNZ r1, mnu_l
mnu_e:
    POP r1
    CALL me_let
    ADDI r4, -1
    JNZ r4, mnu_e
    POP lr
    RET
me_nom:                         ; el nombre de la mision r2 ; usa r1 .. r6
    PUSH lr
    SHLI r2, 4
    ADDI r2, MI_DIR+1
    MOV r5, r2
    LI r6, 0
mno_l:
    MOV r1, r6
    SHRI r1, 2
    ADD r1, r5
    LD r1, r1, 0
    MOV r2, r6
    ANDI r2, 3
    SHLI r2, 3
    SHR r1, r2
    ANDI r1, 255
    JZ r1, sal_x
    CALL me_let
    ADDI r6, 1
    JMP mno_l

str_me1:    .str "Lo armo con lo que ya se hacer. Escribi ejemplos: las "
str_me2:    .str " entradas y la salida (Enter vacio = listo).\n"
str_me3:    .str "ejemplo "
str_me4:    .str ": "
str_me5:    .str "Hacen falta 5 o mas.\n"
str_me6:    .str "Buscando con que se arma...\n"
str_me7:    .str "Con estos no me alcanza. Cuanto da con "
str_me8:    .str "? (n o Enter = no se): "
str_me9:    .str "No me doy cuenta de como se arma con lo que se hacer. Si lo sabes, escribilo: total = alquiler + luz\n"
str_mea:    .str "Encontre como se arma:\n   "
str_mec:    .str "(acerto entradas nuevas: creo que es esta)\n"
str_med:    .str "(todavia no estoy seguro)\n"
.tope 0x9E00                    ; (lo que se trae: MG_NS sectores)

; =====================================================================
;  tk69: EL ROBOT.  Aprende como se mueve probando: elige una fuerza, la hace, mide cuanto avanzo, y arma la regla con lo de siempre.
;  Todo lo que el sistema le preguntaria a una persona ("Cuanto da con 37?", "con 37 me da 720. Esta bien?") lo contesta el, haciendolo.
;  Despues le dan metas: da vuelta la regla (que fuerza queda mas cerca?), la hace, y si no paso lo que esperaba es que algo cambio: lo
;  corrige solo, volviendo a probar cosas de antes para saber si siguen igual.
;     El mundo puede ser de verdad (el robot dice "> 12 : " y alguien, o algo, le contesta cuanto avanzo) o uno inventado aca, con numeros
;  que el robot no mira (solo rb_mundo los lee).
;     Se trae del disco (sectores 87, 88 y 90 a 94) a 0xB400 cada vez que hace falta, como lo de tk68: una busqueda lo puede pisar.
; =====================================================================
.equ RB,       0x5E0A           ; (20 palabras que no pisa ninguna busqueda)
.equ RB_ON,    0x5E0A           ; 1 = tk_linea la contesta el robot
.equ RB_N,     0x5E0B           ; perillas (1 = fuerza ; 2 = fuerza y tiempo), y hasta donde llega cada una
.equ RB_T1,    0x5E0C
.equ RB_T2,    0x5E0D
.equ RB_R,     0x5E0E           ; lo que falta para llegar
.equ RB_GO,    0x5E0F           ; 1 = tiene una meta
.equ RB_P,     0x5E10           ; 1 = ya eligio que hacer, y falta hacerlo
.equ RB_X,     0x5E11           ; la accion (2), lo que espera, y lo que paso
.equ RB_Y,     0x5E13
.equ RB_D,     0x5E14
.equ RB_AC,    0x5E15           ; acciones de esta meta
.equ RB_TR,    0x5E16           ; 1 = la primera vez no le salio: prueba con mas
.equ RB_W,     0x5E17           ; 0 = el mundo es de verdad ; 1 = inventado: k, r, c, j (solo los usa rb_mundo)
.equ RB_WK,    0x5E18
.equ RB_WR,    0x5E19
.equ RB_WC,    0x5E1A
.equ RB_WJ,    0x5E1B
.equ RB_NM,    0x5E1C           ; metas que lleva
.equ RB_SE,    0x5E1D           ; (inventado) el azar
.equ RB_PO,    0xEFF0           ; (inventado) donde esta, donde esta la marca, y lo que mide el pasillo
.equ RB_MA,    0xEFF1
.equ RB_LA,    0xEFF2
.equ RB_VE,    0xEFF3           ; tk70: (rb_erra) cuantas veces mas la repite
.equ RB_TAL,   0x5AE8           ; el talon: lo que queda siempre en memoria (tk_linea salta ahi)
.equ RB_GUA,   0x9E00           ; lo que tiene que quedar cuando empieza de nuevo sin apagar (ov_rein no lo borra)
.equ RB_MAG,   0x524F424F
.equ RB_OB,    0xBFF1           ; tk71: (elegir) lo que se busca
.equ RB_B,     0xBFF0           ; (elegir) lo mejor hasta ahora: a cuanto queda, con que, y lo que espera
.equ RB_MET,   12               ; (inventado) metas, y en cual cambia el piso
.equ RB_CAM,   7
.org 0xB400, 0x5700
rb_contesta:                    ; (rb_talon) la vuelta de tk_linea, en la pila, dice que se pregunto
    LD r1, r0, RT_ON            ; tk71
    JZ r1, rbc_0
    CALL rt_trae
rbc_0:
    LD r1, sp, 0
    LI r2, rb_tab
rbc_l:
    LD r3, r2, 0
    JZ r3, rb_nada
    SUB r3, r1
    JZ r3, rbc_s
    ADDI r2, 2
    JMP rbc_l
rbc_s:
    LD r1, r2, 1
    JR r1
rb_tab:     .word rb_s1, rb_ej, rb_s2, rb_bien, rb_s3, rb_cuanto, rb_s4, rb_usar, rb_s5, rb_dio, rb_s6, rb_nombre, rb_s7, rb_otra, rb_s8, rb_sigue, rb_s9, rb_erra, rb_s10, rb_otravez, 0
rb_nada:                        ; Enter
    ST r0, r0, TK_LEN
rb_finv:                        ; la linea esta en TKB: se ve
    LI r7, 0
rbv_l:
    LD r1, r0, TK_LEN
    SUB r1, r7
    JZ r1, rbv_f
    LD r1, r7, TKB
    CALL putc
    ADDI r7, 1
    JMP rbv_l
rbv_f:
    CALL putnl
rb_fin:                         ; (no se ve)
    LD r1, r0, TK_LEN
    POP lr
    RET
rb_eof:
    LIW r1, 0xFFFFFFFF
    POP lr
    RET

rb_num:                         ; r1 = numero: al final de la linea, con un espacio si ya hay algo
    LD r3, r0, TK_LEN
    JZ r3, rbn_0
    LI r2, 32
    ST r2, r3, TKB
    ADDI r3, 1
rbn_0:
    LI r4, 10000
    LI r5, 0                    ; r5 = 0: todavia no salio ninguna cifra
rbn_l:
    MOV r2, r1
    DIV r2, r4
    OR r5, r2
    JNZ r5, rbn_1
    MOV r6, r4
    SEQI r6, 1
    JZ r6, rbn_2
rbn_1:
    MOV r6, r2
    ADDI r6, 48
    ST r6, r3, TKB
    ADDI r3, 1
rbn_2:
    MUL r2, r4
    SUB r1, r2
    DIVI r4, 10
    JNZ r4, rbn_l
    ST r3, r0, TK_LEN
    RET
rb_texto:                       ; r1 = texto -> la linea, y se ve
    CALL rb_pone
    JMP rb_finv
rb_pone:                        ; r1 = texto -> TKB, TK_LEN
    LI r3, 0
rbp_l:
    MOV r4, r3
    SHRI r4, 2
    ADD r4, r1
    LD r4, r4, 0
    MOV r5, r3
    ANDI r5, 3
    SHLI r5, 3
    SHR r4, r5
    ANDI r4, 255
    JZ r4, rbp_f
    ST r4, r3, TKB
    ADDI r3, 1
    JMP rbp_l
rbp_f:
    ST r3, r0, TK_LEN
    RET

; ---- hacer algo, y mirar que paso -----------------------------------------
rb_hace:                        ; la accion RB_X -> RB_D = r1 = cuanto avanzo ; RB_ON = 0 si se cerro la entrada
    LD r1, r0, RT_ON            ; tk71
    JNZ r1, rt_hace
    PUSH lr
rbh_0:
    LI r1, str_rb1
    CALL puts
    LD r1, r0, RB_X
    CALL putn
    LD r1, r0, RB_N
    SEQI r1, 1
    JNZ r1, rbh_1
    CALL putsp
    LD r1, r0, RB_X+1
    CALL putn
rbh_1:
    LI r1, str_rb2
    CALL puts
    LD r1, r0, RB_W
    JNZ r1, rbh_w
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, rbh_f
    JZ r7, rbh_0                ; (un Enter solo: pregunta de nuevo)
    JMP rbh_f
rbh_w:
    CALL rb_mide
    PUSH r1
    CALL putn
    CALL putnl
    POP r1
rbh_f:
    ST r1, r0, RB_D
    POP lr
    LD r2, r0, RB_W             ; tk70: en el mundo de verdad, yendo a una meta, lo que prueba tambien lo mueve
    JNZ r2, rbh_x
    LD r2, r0, RB_GO
    JZ r2, rbh_x
rb_falta:                       ; r1 = lo que avanzo: lo que falta (si se paso, vuelve) ; r1 queda igual
    LD r2, r0, RB_R
    SUB r2, r1
    MOV r3, r2
    SHRI r3, 31
    JZ r3, rbh_2
    LI r3, 0
    SUB r3, r2
    MOV r2, r3
rbh_2:
    ST r2, r0, RB_R
rbh_x:
    RET
rb_lee:                         ; una linea de verdad -> r1 = el numero, r7 = cuantos vinieron ; RB_ON = 0 si se cerro la entrada
    PUSH lr
    ST r0, r0, RB_ON
    CALL tk_linea
    ADDI r1, 1
    JZ r1, sal_x
    LI r1, 1
    ST r1, r0, RB_ON
    CALL tk_numeros
    LD r7, r0, TK_CNT
    LD r1, r0, TKN
    POP lr
    RET

; ---- lo que contesta ------------------------------------------------------
rb_ej:                          ; "Ejemplo n": las primeras fuerzas, repartidas ; despues, Enter
    LD r7, r0, TK_K
    LD r1, r0, RB_TR
    SHLI r1, 2
    ADDI r1, 5
    MOV r2, r7
    SLT r2, r1
    JZ r2, rb_nada
    LI r10, 1                   ; tk70: (la que sigue de la lista, si no la probo ya: con una perilla que llega a poco, dos dan la misma)
    CALL rb_nueva
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    ST r0, r0, TK_LEN
    LD r1, r0, RB_X
    CALL rb_num
    LD r1, r0, RB_N
    SEQI r1, 1
    JNZ r1, rbj_1
    LD r1, r0, RB_X+1
    CALL rb_num
rbj_1:
    LD r1, r0, RB_D
    CALL rb_num
    JMP rb_fin
rb_reparte:                     ; la fuerza numero r7 -> RB_X ; usa r1, r2
    PUSH lr
    LD r1, r7, rb_pl1
    LD r2, r0, RB_T1
    CALL rb_parte
    ST r1, r0, RB_X
    LD r1, r7, rb_pl2
    LD r2, r0, RB_T2
    CALL rb_parte
    ST r1, r0, RB_X+1
    POP lr
    RET
rb_parte:                       ; r1 / 16 de r2, y al menos 1
    MUL r1, r2
    SHRI r1, 4
    JNZ r1, rbj_2
    LI r1, 1
rbj_2:
    RET
rb_pl1:     .word 2, 5, 8, 12, 16, 3, 6, 10, 14
rb_pl2:     .word 3, 12, 6, 9, 16, 5, 14, 8, 2

rb_bien:                        ; "con X me da Y. Esta bien?"
    LD r1, r0, CH+7
    ST r1, r0, RB_Y
    CALL rb_pide
    JNZ r1, rb_nose
rbb_1:
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    LD r2, r0, RB_Y
    CALL aj_dif                 ; tk70
rbb_2:
    JNZ r1, rb_da
    ST r0, r0, TK_LEN           ; si
    JMP rb_fin
rb_cuanto:                      ; "Cuanto da con X?": todavia no hay regla ; si ve donde cambia, prueba ahi en vez de en X
    CALL rb_ruido               ; tk70: (midiendo con error, lejos unas de otras: las del principio que falten ; de la mayor a la menor, salteadas)
    JZ r1, rbq_m
    LI r7, 4
    LI r10, 7
    CALL rb_nueva
    JNZ r1, rbq_m
    LI r1, RB_X
    LI r2, PQ_Q
    LI r3, 2
    CALL copiar
    JMP rbq_n
rbq_m:
    CALL rb_mejor
rbq_n:
    CALL rb_pide
    JNZ r1, rb_nose
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
rb_da:                          ; lo que paso ("Cuanto tenia que dar?")
    ST r0, r0, TK_LEN
    LD r1, r0, RB_D
    CALL rb_num
    JMP rb_fin
rb_dio:                         ; ("Cuanto tenia que dar?": se ve)
    ST r0, r0, TK_LEN
    LD r1, r0, RB_D
    CALL rb_num
    JMP rb_finv
rb_nose:
    LI r1, str_rb3
    JMP rb_texto
rb_pide:                        ; la entrada que eligio el sistema (PQ_Q) -> RB_X ; r1 = 0 si las perillas llegan hasta ahi
    LD r1, r0, PQ_Q
    ST r1, r0, RB_X
    LD r2, r0, RB_T1
    SLT r2, r1
    LD r1, r0, PQ_Q+1
    ST r1, r0, RB_X+1
    LD r3, r0, RB_T2
    SLT r3, r1
    LD r1, r0, RB_N
    ADDI r1, -1
    AND r1, r3
    OR r1, r2
    RET
rb_sigue:                       ; "Y lo que me ensenaste antes, sigue igual? con X me da Y": lo hace de nuevo, con el que esta mas cerca de lo que fallo
    CALL rb_cerca
    LD r1, r7, 0
    ST r1, r0, RB_X
    LD r1, r7, 1
    ST r1, r0, RB_X+1
    LD r1, r0, RB_N
    ADD r7, r1
    LD r1, r7, 0
    ST r1, r0, RB_Y
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    LD r2, r0, RB_Y
    LI r4, 0                    ; tk70: (si cambio algo, con menos de lo que se tolera al usarla ya se nota)
    CALL rt_sig                 ; tk71
    JMP rbb_2
rb_nombre:                      ; "Como se llama?"
    CALL rt_cual                ; tk71
    JMP rb_texto
rb_otra:                        ; "Otra cosa?": ya sabe (o no le salio) ; empieza de nuevo sin apagar, y sigue
    LIW r1, RB_MAG
    ST r1, r0, RB_GUA
    LI r1, RB
    LI r2, RB_GUA+1
    LI r3, 20
    CALL copiar
    LI r1, RB_PO
    LI r2, RB_GUA+21
    LI r3, 16                   ; tk71
    CALL copiar
    LI r1, str_rb5
    JMP rb_texto

rb_usar:                        ; usando lo que aprendio: hace lo que eligio, y elige lo que sigue
    LD r1, r0, RT_ON            ; tk71
    JNZ r1, rt_usar
    LD r1, r0, MI_US
    JZ r1, rb_nada              ; ("Probame": nada, ya esta seguro)
    LD r1, r0, RB_P
    JZ r1, rbu_m
    ST r0, r0, RB_P
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    LD r2, r0, RB_AC
    ADDI r2, 1
    ST r2, r0, RB_AC
    LD r2, r0, RB_W             ; (tk70: en el mundo de verdad ya lo conto rb_hace)
    JZ r2, rbu_1
    CALL rb_falta
rbu_1:
    CALL rb_mueve
    LD r1, r0, RB_D
    LD r2, r0, RB_Y
    CALL aj_dif                 ; tk70
    JZ r1, rbu_m
    LI r1, str_rb6              ; no paso lo que esperaba
    JMP rb_texto
rbu_m:
    LD r1, r0, RB_GO
    JNZ r1, rbu_e
rbu_g:
    CALL rb_meta
    JNZ r1, rbu_e
    ST r0, r0, RB_ON            ; no hay mas metas
    JMP rb_nada
rbu_e:
    LD r1, r0, AJ_T             ; tk70: (midiendo con error, a la mitad de ese error no vale la pena seguir)
    ADDI r1, 1
    SHRI r1, 1
    LD r2, r0, RB_R
    SLT r1, r2
    JZ r1, rbu_c
    LD r1, r0, RB_AC
    SLTI r1, 6
    JZ r1, rbu_c
    ST r2, r0, RB_OB            ; tk71
    CALL rb_elige
    JZ r1, rbu_a
rbu_c:                          ; llego, o mas cerca no puede
    ST r0, r0, RB_GO
    LD r1, r0, RB_R
    JZ r1, rbu_l
    LI r1, str_rb7
    CALL puts
    LD r1, r0, RB_R
    CALL putn
    LI r1, str_rb8
    CALL puts
    JMP rbu_g
rbu_l:
    LI r1, str_rb9
    CALL puts
    JMP rbu_g
rbu_a:
    LI r1, 1
    ST r1, r0, RB_P
    ST r0, r0, TK_LEN
    LD r1, r0, RB_X
    CALL rb_num
    LD r1, r0, RB_N
    SEQI r1, 1
    JNZ r1, rb_fin
    LD r1, r0, RB_X+1
    CALL rb_num
    JMP rb_fin

rb_elige:                       ; da vuelta la regla: la accion que queda mas cerca de lo que falta -> RB_X, RB_Y ; r1 = 0 si alguna mejora
    PUSH lr
    LD r1, r0, RB_OB            ; (no hacer nada queda a RB_R)
    ST r1, r0, RB_B
    LI r1, 1
    ST r1, r0, PQ_X
    ST r1, r0, PQ_X+1
rbe_l:
    CALL pq_corre
    MOV r4, r1
    LD r2, r0, RB_OB
    SUB r1, r2
    MOV r3, r1
    SHRI r3, 31
    JZ r3, rbe_1
    LI r3, 0
    SUB r3, r1
    MOV r1, r3
rbe_1:
    MOV r3, r1
    LD r2, r0, RB_NM            ; (si varias quedan igual: una meta la primera, otra la ultima ; no quedarse siempre con lo mismo)
    ANDI r2, 1
    LD r5, r0, RB_B
    ADD r2, r5
    SLT r3, r2
    JZ r3, rbe_2
    ST r1, r0, RB_B
    ST r4, r0, RB_Y
    LD r1, r0, PQ_X
    ST r1, r0, RB_X
    LD r1, r0, PQ_X+1
    ST r1, r0, RB_X+1
rbe_2:
    LD r1, r0, PQ_X
    ADDI r1, 1
    ST r1, r0, PQ_X
    LD r2, r0, RB_T1
    SLT r2, r1
    JZ r2, rbe_l
    LI r1, 1
    ST r1, r0, PQ_X
    LD r1, r0, PQ_X+1
    ADDI r1, 1
    ST r1, r0, PQ_X+1
    LD r2, r0, RB_T2            ; (con una sola perilla, 0)
    SLT r2, r1
    JZ r2, rbe_l
    LD r1, r0, RB_B
    LD r2, r0, RB_OB
    SEQ r1, r2
    POP lr
    RET

rb_meta:                        ; -> r1 = 1 y RB_R = a que distancia esta la marca ; 0 = no hay mas
    PUSH lr
    ST r0, r0, CLOCK            ; tk70: (cada meta empieza con todo el tiempo: puede andar horas)
    ST r0, r0, RB_AC
    LI r1, 1
    ST r1, r0, RB_GO
    LD r1, r0, RB_NM
    ADDI r1, 1
    ST r1, r0, RB_NM
    LD r2, r0, RB_W
    JNZ r2, rb_marca
    LI r1, str_rba
    CALL puts
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, sal_0
    ST r1, r0, RB_R
    MOV r1, r7
    SEQI r1, 1
    POP lr
    RET

rb_empieza:                     ; (ov_busca) escribio "robot"
    LI r1, 0xB600               ; el talon, a su lugar
    LI r2, RB_TAL
    LI r3, 24
    CALL copiar
    LD r1, r0, RB_GUA
    LIW r2, RB_MAG
    SUB r1, r2
    JNZ r1, rbi_n
    ST r0, r0, RB_GUA           ; sigue con lo que estaba haciendo
    LI r1, RB_GUA+1
    LI r2, RB
    LI r3, 20
    CALL copiar
    LI r1, RB_GUA+21
    LI r2, RB_PO
    LI r3, 16                   ; tk71
    CALL copiar
    JMP rbi_u
rbi_n:
    LI r1, str_rbb
    CALL puts
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, tk_eof
    JNZ r7, rb_inventa
    LI r1, str_rbc
    CALL puts
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, tk_eof
    MOV r2, r1
    ADDI r2, -1
    SLTI r2, 3
    JZ r2, rbi_n
    MOV r2, r1                  ; tk71: dos motores: cada mision tiene una sola perilla
    SEQI r2, 3
    ST r2, r0, RT_ON
    ADD r2, r2
    SUB r1, r2
    ST r1, r0, RB_N
    LI r1, str_rbd
    CALL puts
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, tk_eof
    ST r1, r0, RB_T1
    LD r1, r0, RB_N
    SUB r7, r1
    JNZ r7, rbi_n
    ADDI r1, -1
    LD r2, r0, TKN+1
    MUL r2, r1
    ST r2, r0, RB_T2
rbi_u:                          ; ya sabe moverse?
    LI r1, 1
    ST r1, r0, RB_ON
    LD r1, r0, RT_ON            ; tk71
    JNZ r1, rt_empieza
    LI r1, str_rb4
    CALL rb_pone
    CALL mi_lee
    CALL mi_busca
    JZ r1, rbi_a
    LD r1, r6, 7
    LD r2, r0, RB_N
    SUB r1, r2
    JNZ r1, rbi_a
    ST r0, r0, RB_NM
    JMP mi_usa
rbi_a:                          ; no: a probar
    LD r1, r0, RB_NM            ; (ya probo: con mas, una vez)
    JZ r1, rbi_1
    LD r1, r0, RB_TR
    JNZ r1, rbi_x
    LI r1, 1
    ST r1, r0, RB_TR
rbi_1:
    LI r1, 1
    ST r1, r0, RB_NM
    LI r1, str_rbe
    LD r2, r0, RT_ON            ; tk71
    JZ r2, rbi_2
    LI r1, str_rt3
rbi_2:
    CALL puts
    LD r1, r0, RB_N
    ST r1, r0, TKN
    JMP tk_pn3
rbi_x:
    ST r0, r0, RB_ON
    LI r1, str_rbf
    CALL puts
    JMP tk_pq
.tope 0xB600
.org RB_TAL, 0x5A00             ; (en el disco va primero en esta parte ; rb_empieza lo copia a su lugar)
rb_talon:                       ; (tk_linea, con RB_ON) trae el robot, y que conteste
    LI r1, 1
    LI r2, 87
    LI r3, 0xB400
    LI r4, 2
    CALL mi_disco
    LI r2, 90
    LI r3, 0xB600
    LI r4, 2
    CALL mi_disco
    LI r2, 68
    LI r3, 0xB800
    LI r4, 1
    CALL mi_disco
    JMP rb_contesta
.tope 0x5B00
.org 0xB618, 0x5A18
; ---- el mundo inventado ----------------------------------------------------
rb_mundo:                       ; cuanto avanza de verdad con RB_X: (k * fuerza - r, y si no llega nada) * tiempo / c + j ; es lo unico que lee k, r, c, j
    LD r1, r0, RB_X
    LD r2, r0, RB_WK
    MUL r1, r2
    LD r2, r0, RB_WR
    MOV r3, r1
    SLT r3, r2
    JNZ r3, rbw_0
    SUB r1, r2
    LD r3, r0, RB_N
    SEQI r3, 1
    JNZ r3, rbw_1
    LD r2, r0, RB_X+1
    MUL r1, r2
rbw_1:
    LD r2, r0, RB_WC
    DIV r1, r2
    LD r2, r0, RB_WJ
    ADD r1, r2
    RET
rbw_0:
    LI r1, 0
    RET
rb_azar:                        ; -> r1 = 0 .. 32767
    LD r1, r0, RB_SE
    LIW r2, 1103515245
    MUL r1, r2
    ADDI r1, 12345
    ST r1, r0, RB_SE
    SHRI r1, 16
    ANDI r1, 0x7FFF
    RET
rb_inventa:                     ; r1 = numero: un mundo distinto con cada uno
    ST r1, r0, RB_SE
    CALL rb_error
    ST r1, r0, RB_WC
    ST r1, r0, RB_N
    ST r0, r0, RB_WR
    ST r0, r0, RB_WJ
    ST r0, r0, RB_T2
    LI r1, 60
    ST r1, r0, RB_T1
    CALL rb_azar
    MODI r1, 9
    ADDI r1, 3
    ST r1, r0, RB_WK
    CALL rb_azar
    MOV r7, r1
    MODI r7, 5
    CALL rb_azar
    MOV r2, r7
    SEQI r2, 1
    JZ r2, rbo_2
    MODI r1, 40                 ; roce
    ADDI r1, 5
    ST r1, r0, RB_WR
rbo_2:
    MOV r2, r7
    SEQI r2, 2
    JZ r2, rbo_3
    MODI r1, 5                  ; una reduccion
    ADDI r1, 3
    ST r1, r0, RB_WC
rbo_3:
    MOV r2, r7
    SEQI r2, 3
    JZ r2, rbo_4
    MODI r1, 30                 ; arranca de golpe
    ADDI r1, 3
    ST r1, r0, RB_WJ
rbo_4:
    MOV r2, r7
    SEQI r2, 4
    JZ r2, rbo_5
    MODI r1, 16                 ; fuerza y tiempo, con roce
    ADDI r1, 3
    ST r1, r0, RB_WR
    LI r1, 2
    ST r1, r0, RB_N
    LI r1, 40
    ST r1, r0, RB_T1
    LI r1, 12
    ST r1, r0, RB_T2
rbo_5:
    LD r1, r0, RB_T1            ; el pasillo: el doble de lo mas que llega ; empieza en el medio
    ST r1, r0, RB_X
    LD r1, r0, RB_T2
    ST r1, r0, RB_X+1
    CALL rb_mundo
    ST r1, r0, RB_PO
    ST r1, r0, RB_MA
    ADD r1, r1
    ST r1, r0, RB_LA
    JMP rbi_u
rb_marca:                       ; (rb_meta, con un mundo inventado ; r1 = cual)
    MOV r2, r1
    SEQI r2, RB_CAM
    JZ r2, rbk_1
    CALL rb_azar
    MODI r1, 3
    ADDI r1, 2
    LD r2, r0, RB_WK
    ADD r2, r1
    ST r2, r0, RB_WK
    LI r1, str_rbg
    CALL puts
    LD r1, r0, RB_NM
rbk_1:
    SLTI r1, RB_MET+1
    JZ r1, sal_x
rbk_2:
    CALL rb_azar
    LD r2, r0, RB_T1
    MOD r1, r2
    ADDI r1, 1
    ST r1, r0, RB_X
    CALL rb_azar
    LD r2, r0, RB_T2
    MOD r1, r2
    ADDI r1, 1
    ST r1, r0, RB_X+1
    CALL rb_mundo
    JZ r1, rbk_2
    LD r2, r0, RB_LA
    SHRI r2, 1
    MOV r3, r2
    SLT r3, r1
    JNZ r3, rbk_2
    ST r1, r0, RB_R
    LD r3, r0, RB_PO            ; para el lado que haya lugar
    MOV r4, r3
    SLT r4, r2
    JNZ r4, rbk_3
    SUB r3, r1
    JMP rbk_4
rbk_3:
    ADD r3, r1
rbk_4:
    ST r3, r0, RB_MA
    LI r1, str_rbh
    CALL puts
    LD r1, r0, RB_R
    CALL putn
    CALL putnl
    CALL rb_dibuja
    LI r1, 1
    POP lr
    RET
rb_cerca:                       ; de los ejemplos de antes (MI_KM), el mas cerca del que fallo (MI_E) -> r7 = MG_J = donde esta
    PUSH lr
    LI r4, 0                    ; r4 = cual ; r5 = la menor distancia
    LIW r5, 0x7FFFFFFF
    LI r7, MI_KM+4
rbq_l:
    LD r1, r0, MG_NK
    SUB r1, r4
    JZ r1, rbq_f
    LD r1, r7, 0
    LD r2, r0, MI_E
    SUB r1, r2
    CALL rb_abs
    MOV r6, r1
    LD r1, r0, RB_N
    SEQI r1, 1
    JNZ r1, rbq_1
    LD r1, r7, 1                ; (el tiempo llega a menos: cada uno vale por 3)
    LD r2, r0, MI_E+1
    SUB r1, r2
    CALL rb_abs
    MULI r1, 3
    ADD r6, r1
rbq_1:
    LD r3, r0, TK_K             ; (los nuevos no: estan adelante, en MGEN)
rbq_v:
    JZ r3, rbq_3
    ADDI r3, -1
    LD r1, r0, RB_N
    ADDI r1, 1
    MUL r1, r3
    LD r2, r1, MGEN+4
    LD r8, r7, 0
    SUB r2, r8
    JNZ r2, rbq_v
    LD r2, r0, RB_N
    SEQI r2, 1
    JNZ r2, rbq_2
    LD r2, r1, MGEN+5
    LD r8, r7, 1
    SUB r2, r8
    JZ r2, rbq_2
    JMP rbq_v
rbq_3:
    MOV r1, r6
    SLT r1, r5
    JZ r1, rbq_2
    MOV r5, r6
    ST r7, r0, MG_J
rbq_2:
    ADDI r4, 1
    ADDI r7, 1
    LD r1, r0, RB_N
    ADD r7, r1
    JMP rbq_l
rbq_f:
    LD r7, r0, MG_J
    POP lr
    RET
rb_mejor:                       ; (una perilla) de tres ejemplos seguidos, donde mas cambia la pendiente: PQ_Q = la mitad del hueco mas grande de los dos
    LD r1, r0, RB_N
    SEQI r1, 1
    JNZ r1, rbg_1
    RET
rbg_1:
    PUSH lr
    LI r12, 0                   ; r12 = lo que mas cambio ; r11 = ejemplo ; r10 = la fuerza menor que ya probo
    LI r11, 0
    LI r10, 999
rbg_l:
    LD r1, r0, TK_K
    SUB r1, r11
    JZ r1, rbg_f
    MOV r1, r11
    ADD r1, r1
    LD r7, r1, MGEN+4           ; r7, r8 = este ; r3 = el de antes (0 = no hay) ; r4 = el que sigue
    LD r8, r1, MGEN+5
    LI r3, 0
    LI r4, 0
    LI r5, 0                    ; r5 = para comparar
rbg_v:
    LD r1, r0, TK_K
    SUB r1, r5
    JZ r1, rbg_w
    MOV r6, r5
    ADD r6, r6
    ADDI r6, MGEN+4
    LD r9, r6, 0
    MOV r1, r9
    SLT r1, r7
    JZ r1, rbg_2
    JZ r3, rbg_a                ; menor que este: el mayor de esos
    LD r1, r3, 0
    SLT r1, r9
    JZ r1, rbg_n
rbg_a:
    MOV r3, r6
    JMP rbg_n
rbg_2:
    MOV r1, r7
    SLT r1, r9
    JZ r1, rbg_n
    JZ r4, rbg_b                ; mayor: el menor de esos
    LD r1, r4, 0
    MOV r2, r9
    SLT r2, r1
    JZ r2, rbg_n
rbg_b:
    MOV r4, r6
rbg_n:
    ADDI r5, 1
    JMP rbg_v
rbg_w:
    ADDI r11, 1
    JNZ r3, rbg_e
    MOV r10, r7
    JMP rbg_l
rbg_e:
    JZ r4, rbg_l
    LD r5, r3, 0                ; r5 = hueco de antes ; r6 = el que sigue
    LD r1, r3, 1
    MOV r3, r8
    SUB r3, r1                  ; r3, r4 = lo que sube en cada uno
    MOV r1, r7
    SUB r1, r5
    MOV r5, r1
    LD r6, r4, 0
    LD r4, r4, 1
    SUB r4, r8
    SUB r6, r7
    MUL r4, r5
    MUL r3, r6
    MOV r1, r4
    SUB r1, r3
    CALL rb_abs
    SHLI r1, 4
    MOV r2, r5
    MUL r2, r6
    DIV r1, r2
    MOV r2, r12
    SLT r2, r1
    JZ r2, rbg_l
    MOV r2, r5                  ; el mas grande de los dos huecos
    SLT r2, r6
    JZ r2, rbg_c
    MOV r2, r6
    SHRI r2, 1
    JZ r2, rbg_l
    ADD r2, r7
    JMP rbg_d
rbg_c:
    MOV r2, r5
    SHRI r2, 1
    JZ r2, rbg_l
    MOV r3, r7
    SUB r3, r2
    MOV r2, r3
rbg_d:
    MOV r12, r1
    ST r2, r0, PQ_Q
    JMP rbg_l
rbg_f:                          ; no cambia en ningun lado, o ya no hay hueco: quiza es mas abajo de todo lo que probo
    JNZ r12, sal_x
    SHRI r10, 1
    MOV r1, r10
    SLTI r1, 2
    JNZ r1, sal_x
    ST r10, r0, PQ_Q
    POP lr
    RET

rb_erra:                        ; tk70: "si tus numeros pueden errar un poco ...": repite (hasta 3 veces) lo que mas se aleja de la cuenta ; si no sale siempre lo mismo, si
    LD r9, r0, TK_K
    LI r8, 0                    ; r8 = la mayor diferencia ; r7 = cual
rbo_l:
    ADDI r9, -1
    LD r1, r9, AJ_C
    LD r2, r9, AJ_Y
    SUB r1, r2
    CALL rb_abs
    MOV r2, r8
    SLT r2, r1
    JZ r2, rbo_n
    MOV r8, r1
    MOV r7, r9
rbo_n:
    JNZ r9, rbo_l
    LD r1, r7, AJ_Y
    ST r1, r0, RB_Y
    LD r1, r0, RB_N
    ADDI r1, 1
    MUL r1, r7
    LD r2, r1, MGEN+4
    ST r2, r0, RB_X
    LD r2, r1, MGEN+5
    ST r2, r0, RB_X+1
    LI r1, 3
rbo_r:
    ST r1, r0, RB_VE
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    LD r2, r0, RB_Y
    SUB r1, r2
    JNZ r1, rbo_s
    LD r1, r0, RB_VE
    ADDI r1, -1
    JNZ r1, rbo_r
    JMP rb_nada
rbo_s:
    LI r1, str_rbi
    JMP rb_texto

rb_mueve:                       ; (mundo inventado) avanzo RB_D hacia la marca: donde quedo
    LD r1, r0, RB_W
    JNZ r1, rbz_1
    RET
rbz_1:
    LD r1, r0, RB_PO
    LD r2, r0, RB_D
    LD r3, r0, RB_MA
    MOV r4, r1
    SLT r4, r3
    JNZ r4, rbz_2
    SUB r1, r2
    JMP rbz_3
rbz_2:
    ADD r1, r2
rbz_3:
    ST r1, r0, RB_PO
rb_dibuja:                      ; |......R.......M......|
    PUSH lr
    LI r1, 124
    CALL putc
    LD r7, r0, RB_PO
    MULI r7, 59
    LD r2, r0, RB_LA
    DIV r7, r2
    LD r8, r0, RB_MA
    MULI r8, 59
    DIV r8, r2
    LI r9, 0
rbd_l:
    LI r1, 46
    MOV r2, r9
    SUB r2, r8
    JNZ r2, rbd_1
    LI r1, 77
rbd_1:
    MOV r2, r9
    SUB r2, r7
    JNZ r2, rbd_2
    LI r1, 82
rbd_2:
    CALL putc
    ADDI r9, 1
    MOV r2, r9
    SLTI r2, 60
    JNZ r2, rbd_l
    LI r1, 124
    CALL putc
    CALL putnl
    POP lr
    RET

str_rb1:    .str "> "
str_rb2:    .str " : "
str_rb3:    .str "n"
str_rb4:    .str "avanzar"
str_rb5:    .str "robot"
str_rb6:    .str "no"
str_rb7:    .str "(mas cerca no puedo: me faltan "
str_rb8:    .str ")\n"
str_rb9:    .str "(llegue)\n"
str_rba:    .str "Meta (Enter = basta): "
str_rbc:    .str "Cuantas perillas tengo (1 = fuerza ; 2 = fuerza y tiempo ; 3 = dos motores)? "
str_rbd:    .str "Hasta cuanto llega cada una? "
str_rbe:    .str "No se cuanto avanzo con cada fuerza: a probar.\n"
str_rbf:    .str "(no me doy cuenta de como me muevo)\n"
str_rbg:    .str "(le cambiaron el piso, y no le avisan)\n"
str_rbh:    .str "Meta: a "
str_rbi:    .str "s"
.tope 0xB800

; ---- tk70: el robot, un sector mas (68) --------------------------------------
.org 0xB800, 0x4400
rb_mide:                        ; (mundo inventado) lo que avanza de verdad, y si mide con error (RB_W = 1 + E), hasta E de mas o de menos
    PUSH lr
    CALL rb_mundo
    JZ r1, sal_x
    LD r2, r0, RB_W
    ADDI r2, -1
    JZ r2, sal_x
    PUSH r1
    PUSH r2
    CALL rb_azar
    POP r2
    MOV r3, r2
    ADD r3, r3
    ADDI r3, 1
    MOD r1, r3
    POP r3
    ADD r1, r3
    SUB r1, r2
    MOV r2, r1
    SHRI r2, 31
    JZ r2, sal_x
    JMP sal_0
rb_abs:                         ; r1 -> |r1| ; usa r2
    MOV r2, r1
    SHRI r2, 31
    JZ r2, rba_1
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
rba_1:
    RET
rt_dice:                        ; "> 20 23 : "
    ST r1, r0, RT_L
    ST r2, r0, RT_D
    PUSH lr
    LI r1, str_rb1
    CALL puts
    LD r1, r0, RT_L
    CALL putn
    CALL putsp
    LD r1, r0, RT_D
    CALL putn
    LI r1, str_rb2
    CALL puts
    POP lr
    RET
rt_dif:                         ; lo que midio (r1) es lo que esperaba (r2)? -> r1 = 0 si ; un dieciseisavo mas o menos no es que algo cambio: lo que falta, lo corrige mirando
    MOV r3, r1
    SUB r3, r2
    MOV r4, r2
    SHRI r4, 4
    ADD r3, r4
    ADD r4, r4
    SLT r4, r3
    JNZ r4, aj_dif
    LI r1, 0
    RET
rt_olvida:                      ; no pudo corregirla: la olvida, y la aprende de nuevo de cero (lo que vio antes ya no sirve)
    ST r0, r0, RT_FA
    ST r0, r0, MI_CA
    LI r1, MI_NOM
    LI r2, MI_T
    CALL mi_seis
    CALL mi_busca
    ST r0, r6, 0
    LI r1, 2
    CALL mi_dirs
    JMP rb_nada
rt_cual:                        ; tk71: -> r1 = el nombre de lo que esta aprendiendo
    LI r1, str_rb4
    LD r2, r0, RT_ON
    JZ r2, rba_1
    LD r1, r0, RT_QU
    LD r1, r1, rt_noms
    RET
rt_empieza:                     ; (rbi_u) dos motores
    CALL rt_trae
    LD r1, r0, RB_T1            ; (la tabla de parejas llega a 250)
    SLTI r1, 251
    JNZ r1, rt_sigue
    LI r1, 250
    ST r1, r0, RB_T1
    JMP rt_sigue
rt_sig:                         ; (rb_sigue) algo cambio? con dos motores, un dieciseisavo mas o menos no es nada
    LD r3, r0, RT_ON
    JZ r3, aj_dif0
    JMP rt_dif
rt_trae:                        ; lo de los dos motores (sectores 100 a 103), y la tabla de parejas ; RT_IM: le piden un ejemplo, o cuanto da con otro?
    PUSH lr
    LD r1, sp, 1
    MOV r2, r1
    LI r3, rb_s1
    SEQ r1, r3
    LI r3, rb_s3
    SEQ r2, r3
    OR r1, r2
    ST r1, r0, RT_IM
    LI r1, 1
    LI r2, 100
    LI r3, 0xB900
    LI r4, 3
    CALL mi_disco
    LI r2, 103
    LI r3, 0xBE00
    LI r4, 1
    CALL mi_disco
    LI r2, RT_TS
    LI r3, RT_T
    LI r4, 1
    CALL mi_disco
    POP lr
    RET
rb_error:                       ; (rb_inventa) r1 = el numero: desde 100, mide con error -> r1 = 1 ; tk71: desde 200, dos motores
    MOV r2, r1
    SLTI r2, 200
    JNZ r2, rbye_1
    CALL rt_trae
    JMP rt_inventa
rbye_1:
    SLTI r1, 100
    XORI r1, 1
    ADD r1, r1
    ADDI r1, 1                  ; 1, o 3 (hasta 2 de mas o de menos)
    ST r1, r0, RB_W
    LI r1, 1
    RET
rb_ruido:                       ; (rb_cuanto) -> r1 = AJ_T ; si con 7 ejemplos no hay regla y no se sabe si mide con error, repite una: si no sale lo mismo, si
    LD r1, r0, AJ_T
    JNZ r1, rbr_x
    LD r1, r0, TK_K
    SEQI r1, 7
    LD r2, r0, AJ_NO
    SEQI r2, 0
    AND r1, r2
    JZ r1, rbr_x
    PUSH lr
    LD r2, r0, RB_N
    ADDI r2, 1
    MULI r2, 6                  ; (la ultima)
    LD r1, r2, MGEN+4
    ST r1, r0, RB_X
    LD r1, r2, MGEN+5
    ST r1, r0, RB_X+1
    LD r1, r0, RB_N
    ADD r2, r1
    LD r1, r2, MGEN+4
    ST r1, r0, RB_Y
    CALL rb_hace
    LD r2, r0, RB_Y
    SUB r1, r2
    JZ r1, sal_x
    LI r1, 1
    ST r1, r0, AJ_T
    ST r0, r0, AJ_P
    ST r0, r0, AJ_SX
    ST r0, r0, AJ_SY
    POP lr
rbr_x:
    RET
rb_nueva:                       ; de la lista de fuerzas, desde la numero r7 y de a r10, la primera que no esta entre los ejemplos -> RB_X ; r1 = 0 si hay
    PUSH lr
    LI r9, 9
rbn_a:
    CALL rb_reparte
    LD r8, r0, TK_K
    LI r3, MGEN+4
rbn_b:
    JZ r8, sal_0
    ADDI r8, -1
    LD r1, r3, 0
    LD r2, r0, RB_X
    SUB r1, r2
    ADDI r3, 1
    LD r4, r0, RB_N
    SEQI r4, 1
    JNZ r4, rbn_c
    LD r4, r3, 0
    ADDI r3, 1
    LD r2, r0, RB_X+1
    SUB r4, r2
    OR r1, r4
rbn_c:
    ADDI r3, 1
    JNZ r1, rbn_b
    ADD r7, r10
    MODI r7, 9
    ADDI r9, -1
    JNZ r9, rbn_a
    JMP sal_1
rb_otravez:                     ; "no va con los demas.  Medilo de nuevo": lo hace de nuevo
    LD r7, r0, AJ_EX
    LD r1, r0, RB_N
    ADDI r1, 1
    MUL r7, r1
    LD r1, r7, MGEN+4
    ST r1, r0, RB_X
    LD r1, r7, MGEN+5
    ST r1, r0, RB_X+1
    CALL rb_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    JMP rb_da
str_rbb:    .str "Soy un robot: pruebo, miro cuanto avanzo, y aprendo solo.\nMundo (Enter = de verdad, me decis vos cuanto avance ; un numero = uno inventado ; desde 100, mide con error ; desde 200, dos motores en un cuarto): "
.tope 0xB900

; =====================================================================
;  tk71: UN ROBOT CON DOS MOTORES, EN UN CUARTO.  Son tres misiones de una entrada, y cada una se aprende (como siempre: rb_*) cuando hace falta:
;     derecha   = el motor izquierdo solo: fuerza -> grados que dobla
;     izquierda = el derecho solo
;     adelante  = los dos: fuerza del izquierdo -> pasos.  La del derecho sale de las otras dos, sin probar: la que doblaria lo mismo para el otro lado
;     La marca se la dan una vez (a que distancia y hacia donde) ; despues lleva la cuenta el: donde esta y hacia donde mira, con lo que avanzo y lo que doblo.
;  Si al ir adelante se tuerce, prueba cada rueda sola: la que cambio, la aprende de nuevo.
;     Se trae del disco (sectores 100 a 102, y la tabla de parejas, 137) a 0xB900, y solo con dos motores.
; =====================================================================
.equ RT_K,     0xEFF1           ; (RB_MA) pasos que avanza por cada grado que dobla con un motor solo, * 256
.equ RT_TM,    0xEFF2           ; (RB_LA) hasta donde llega cada motor
.equ RT_UL,    0x5E0E           ; (RB_R) la ultima que quiso aprender + 1
.equ RT_FA,    0xEFF0           ; (RB_PO) 1 = quiso corregir la que esta usando, y no le salio
.equ RT_ON,    0xEFF4           ; 1 = dos motores
.equ RT_QU,    0xEFF5           ; lo que esta aprendiendo o usando: 0 = adelante ; 1 = derecha ; 2 = izquierda
.equ RT_X,     0xEFF6           ; donde esta (pasos * 16), y hacia donde mira (grados)
.equ RT_Y,     0xEFF7
.equ RT_H,     0xEFF8
.equ RT_MX,    0xEFF9           ; donde esta la marca
.equ RT_MY,    0xEFFA
.equ RT_RD,    0xEFFB           ; a esto o menos (pasos * 16), llego
.equ RT_RE,    0xEFFC           ; se torcio: 1 = falta probar la derecha y la izquierda ; 2 = la izquierda
.equ RT_FX,    0xEFFD           ; con que fuerza se torcio
.equ RT_NG,    0xEFFE           ; metas que lleva
.equ RT_YA,    0xEFFF           ; en esta meta: 1 = ya reviso ; 2 = girando no mejora: adelante
.equ RT_T,     0xBC00           ; (sector 137) por cada fuerza del izquierdo: con cual va derecho el otro, y (arriba) cuantos grados doblaria solo ; [0] = hasta donde hay pareja ; [254] = 1: adelante salio de esta tabla ; [255] = RT_K
.equ RT_TS,    137
.equ RT_I,     0xBD00           ; (rt_par) grados por cada fuerza del derecho
.equ RT_L,     0xBFE0           ; la accion, y lo que midio
.equ RT_D,     0xBFE1
.equ RT_AV,    0xBFE2
.equ RT_GI,    0xBFE3
.equ RT_IZ,    0xBFE4           ; 1 = para la izquierda
.equ RT_S,     0xBFE5           ; (rt_giro) donde estaba (3), y lo mejor: a cuanto queda, con que, y lo que espera
.equ RT_BL,    0xBFE8
.equ RT_BX,    0xBFE9
.equ RT_BM,    0xBFEA
.equ RT_P,     0xBFEB
.equ RT_IM,    0xBFEC           ; 1 = le piden un ejemplo, o cuanto da con otro (no si esta bien)
.org 0xB900, 0x6400
; ---- donde esta -------------------------------------------------------------
rt_sen:                         ; r1 = medios grados -> r1 = seno * 4096 (con signo ; la cuenta de Bhaskara: erra menos de 2 por mil) ; usa r2, r3, r4
    MODI r1, 720
    MOV r4, r1
    SLTI r4, 360
    JNZ r4, rts_1
    ADDI r1, -360
rts_1:
    LI r2, 360
    SUB r2, r1
    MUL r2, r1
    MOV r1, r2
    SHLI r1, 14
    LIW r3, 162000
    SUB r3, r2
    DIV r1, r3
    JNZ r4, rts_2
rt_neg:
    LI r2, 0
    SUB r2, r1
    MOV r1, r2
rts_2:
    RET
rt_des:                         ; r1 (con signo) / 4096
    LIW r2, 0x80000000
    ADD r1, r2
    SHRI r1, 12
    LIW r2, 0x80000
    SUB r1, r2
    RET
rt_anda:                        ; avanzo RT_AV y doblo RT_GI (RT_IZ = 1: a la izquierda), en arco: donde queda
    PUSH lr
    LD r10, r0, RT_AV           ; r10 = en linea recta, * 16
    LD r11, r0, RT_GI
    SHLI r10, 4
    JZ r11, rtn_1
    MOV r1, r11
    CALL rt_sen
    LD r10, r0, RT_AV
    MULI r10, 47                ; (16 * 360 / (pi * 4096) = 47 / 105)
    MULI r11, 105
    MUL r10, r1
    MOV r2, r10
    SHRI r2, 31
    JZ r2, rtn_0
    LI r2, 0
    SUB r2, r10
    DIV r2, r11
    LI r10, 0
    SUB r10, r2
    JMP rtn_1
rtn_0:
    DIV r10, r11
rtn_1:
    LD r9, r0, RT_GI
    LD r1, r0, RT_IZ
    JZ r1, rtn_2
    LI r1, 7200
    SUB r1, r9
    MOV r9, r1
rtn_2:
    LD r8, r0, RT_H
    MOV r7, r8                  ; r7 = para donde fue, en medios grados
    ADD r7, r7
    ADD r7, r9
    ADD r8, r9
    MODI r8, 360
    ST r8, r0, RT_H
    MOV r1, r7
    CALL rt_sen
    MUL r1, r10
    CALL rt_des
    LD r2, r0, RT_X
    ADD r1, r2
    ST r1, r0, RT_X
    MOV r1, r7
    ADDI r1, 180
    CALL rt_sen
    MUL r1, r10
    CALL rt_des
    LD r2, r0, RT_Y
    ADD r1, r2
    ST r1, r0, RT_Y
    POP lr
    RET
rt_lado:                        ; donde queda la marca: r8 = para adelante (con signo) ; r7 = para el costado, y r6 = 1 si es la izquierda (pasos * 16)
    PUSH lr
    LD r1, r0, RT_H
    ADD r1, r1
    MOV r11, r1
    CALL rt_sen
    MOV r9, r1
    MOV r1, r11
    ADDI r1, 180
    CALL rt_sen
    MOV r10, r1
    LD r7, r0, RT_MX
    LD r1, r0, RT_X
    SUB r7, r1
    LD r8, r0, RT_MY
    LD r1, r0, RT_Y
    SUB r8, r1
    MOV r1, r7                  ; adelante = dx * sen + dy * cos ; al costado = dx * cos - dy * sen
    MUL r1, r9
    MOV r2, r8
    MUL r2, r10
    ADD r1, r2
    MUL r7, r10
    MUL r8, r9
    SUB r7, r8
    CALL rt_des
    MOV r8, r1
    MOV r1, r7
    CALL rt_des
    MOV r6, r1
    SHRI r6, 31
    CALL rb_abs
    MOV r7, r1
    POP lr
    RET
rt_cuad:                        ; (despues de rt_lado) r1 = la distancia al cuadrado, en cuartos de paso
    MOV r1, r8
    PUSH lr
    CALL rb_abs
    POP lr
    SHRI r1, 2
    MUL r1, r1
    MOV r2, r7
    SHRI r2, 2
    MUL r2, r2
    ADD r1, r2
    RET
rt_dist:                        ; r1 = la distancia en pasos
    PUSH lr
    CALL rt_lado
    CALL rt_cuad
    SHRI r1, 4
    LI r2, 0
rtd_l:
    ADDI r2, 1
    MOV r3, r2
    MUL r3, r3
    SLT r3, r1
    JNZ r3, rtd_l
    MOV r1, r2
    POP lr
    RET
rt_pone:                        ; la marca, a r7 pasos * 16 y hacia r8 grados ; y desde donde vale como llegar: un decimo (algo menos), y no menos de 9 pasos
    PUSH lr
    LD r1, r0, RT_H
    ADD r8, r1
    ADD r8, r8
    MOV r1, r8
    CALL rt_sen
    MUL r1, r7
    CALL rt_des
    LD r2, r0, RT_X
    ADD r1, r2
    ST r1, r0, RT_MX
    MOV r1, r8
    ADDI r1, 180
    CALL rt_sen
    MUL r1, r7
    CALL rt_des
    LD r2, r0, RT_Y
    ADD r1, r2
    ST r1, r0, RT_MY
    MOV r1, r7
    POP lr
rt_radio:                       ; (r1 = pasos * 16)
    MULI r1, 23
    SHRI r1, 8
    MOV r2, r1
    SLTI r2, 144
    JZ r2, rtr_1
    LI r1, 144
rtr_1:
    ST r1, r0, RT_RD
    RET

; ---- hacer algo, y mirar que paso -------------------------------------------
rt_accion:                      ; r1 = el motor izquierdo, r2 = el derecho -> RT_AV, RT_GI, y donde quedo ; RB_ON = 0 si se cerro la entrada
    PUSH lr
rta_0:
    CALL rt_dice
    LD r1, r0, RB_W
    JNZ r1, rta_w
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, sal_x
    SEQI r7, 2                  ; (dos numeros: cuanto avanzo, y cuanto doblo)
    JNZ r7, rta_4
    LD r1, r0, RT_L
    LD r2, r0, RT_D
    JMP rta_0
rta_4:
    LD r1, r0, TKN
    LD r2, r0, TKN+1
    JMP rta_1
rta_w:
    CALL rt_mundo
    PUSH r1
    PUSH r2
    CALL putn
    CALL putsp
    LD r1, sp, 0
    CALL putn
    CALL putnl
    POP r2
    POP r1
rta_1:
    ST r1, r0, RT_AV
    LD r3, r0, RT_D             ; con uno solo ya se sabe para donde ; con los dos, 350 es 10 a la izquierda
    JZ r3, rta_d
    LD r3, r0, RT_L
    JZ r3, rta_i
    LI r3, 180
    SLT r3, r2
    JZ r3, rta_2
    LI r3, 360
    SUB r3, r2
    MOV r2, r3
    LI r3, 1
    JMP rta_2
rta_d:
    LI r3, 0
    JMP rta_3
rta_i:
    LI r3, 1
rta_3:
    LD r4, r0, RT_K             ; (cuanto avanza por grado: de los giros grandes, que son los que mejor lo dicen)
    SEQI r4, 0
    XORI r4, 1
    SHLI r4, 6
    ADDI r4, 20
    MOV r5, r2
    SLT r5, r4
    JNZ r5, rta_2
    SHLI r1, 8
    DIV r1, r2
    ST r1, r0, RT_K
rta_2:
    ST r3, r0, RT_IZ
    ST r2, r0, RT_GI
    CALL rt_anda
    POP lr
    RET
rt_hace:                        ; (rb_hace) la fuerza RB_X en lo que esta haciendo -> RB_D = r1 = cuantos grados doblo, o cuanto avanzo
    PUSH lr
    LD r1, r0, RB_X             ; (con 0 no hace falta probar)
    JZ r1, rth_f
    LD r1, r0, RT_QU
    JNZ r1, rth_1
    LD r1, r0, RB_X             ; adelante: lo que hace cada motor solo se suma: para los ejemplos no hace falta probar, ya lo sabe
    LD r2, r1, RT_T
    ANDI r2, 255
    LD r3, r0, RT_K
    LD r4, r0, RT_IM
    MUL r4, r3
    LD r3, r0, RB_TR            ; (si asi no le salio, la segunda vez prueba de verdad)
    XORI r3, 1
    MUL r4, r3
    JZ r4, rth_5
    CALL rt_dice
    LD r1, r0, RB_X
    LD r1, r1, RT_T
    SHRI r1, 8
    LD r2, r0, RT_K
    MUL r1, r2
    ADDI r1, 64
    SHRI r1, 7
    PUSH r1
    CALL putn
    LI r1, str_rt4
    CALL puts
    POP r1
    JMP rth_f
rth_5:
    LD r1, r0, MI_US            ; aprendiendo a ir adelante: si la marca quedo atras, primero se da vuelta (si no, se va cada vez mas lejos)
    JNZ r1, rth_0
    CALL rt_lado
    SHRI r8, 31
    JZ r8, rth_0
    MOV r1, r6
    CALL rt_giro
    LD r1, r0, RT_BX
    LD r2, r0, RT_P
    JZ r2, rth_v
    LD r2, r1, RT_T
    ANDI r2, 255
    LI r1, 0
rth_v:
    CALL rt_accion
    LD r1, r0, RB_ON
    JZ r1, sal_x
rth_0:
    LD r1, r0, RB_X
    LD r2, r1, RT_T
    ANDI r2, 255
    CALL rt_accion
    LD r1, r0, RT_AV
    JMP rth_f
rth_1:
    LD r2, r0, RB_X
    SEQI r1, 1
    JZ r1, rth_2
    MOV r1, r2
    LI r2, 0
rth_2:
    CALL rt_accion
    LD r1, r0, RT_GI
rth_f:
    ST r1, r0, RB_D
    POP lr
    RET
rt_giro:                        ; doblando a la derecha (r1 = 0) o a la izquierda (1), con que fuerza queda la marca mas de frente, contando el arco -> RT_BX, RT_BM ; RT_BL = r1 = a cuanto
    PUSH lr
    ST r1, r0, RT_P
    LI r1, RT_X
    LI r2, RT_S
    LI r3, 3
    CALL copiar
    LIW r1, 0x7FFFFFFF
    ST r1, r0, RT_BL
    LI r1, 1
rtg_l:
    ST r1, r0, PQ_X
    LD r2, r0, RT_QU            ; (con la regla ; o, si esta aprendiendo a ir adelante, con la tabla)
    JZ r2, rtg_t
    CALL pq_corre
    JMP rtg_1
rtg_t:
    LD r1, r1, RT_T
    SHRI r1, 8
rtg_1:
    ST r1, r0, RT_GI
    LD r2, r0, RT_K
    MUL r1, r2
    SHRI r1, 8
    ST r1, r0, RT_AV
    LD r1, r0, RT_P
    ST r1, r0, RT_IZ
    CALL rt_anda
    CALL rt_lado
    MOV r1, r8
    SHRI r1, 31
    JZ r1, rtg_2
    LIW r7, 0x100000            ; (de espaldas, solo si no hay otra: la que la deja menos atras)
    SUB r7, r8
rtg_2:
    LI r1, RT_S
    LI r2, RT_X
    LI r3, 3
    CALL copiar
    LD r2, r0, RT_BL
    MOV r1, r7
    SLT r1, r2
    JZ r1, rtg_3
    ST r7, r0, RT_BL
    LD r1, r0, PQ_X
    ST r1, r0, RT_BX
    LD r1, r0, RT_GI
    ST r1, r0, RT_BM
rtg_3:
    LD r1, r0, PQ_X
    ADDI r1, 1
    LD r2, r0, RT_TM
    SLT r2, r1
    JZ r2, rtg_l
    LD r1, r0, RT_BL
    POP lr
    RET

; ---- que hace falta ahora ---------------------------------------------------
rt_que:                         ; -> r1 = 0 adelante ; 1 derecha ; 2 izquierda ; 3 = no hay mas metas
    PUSH lr
rtq_0:
    LD r1, r0, RB_GO
    JNZ r1, rtq_1
    CALL rt_meta
    JNZ r1, rtq_0
    LI r1, 3
    POP lr
    RET
rtq_1:
    LD r1, r0, RT_RE
    JNZ r1, sal_x
    CALL rt_lado
    CALL rt_cuad
    LD r3, r0, RT_RD            ; llego?
    MOV r2, r3
    SHRI r2, 2
    MUL r2, r2
    SLT r2, r1
    JZ r2, rtq_l
    LD r1, r0, RB_AC
    SLTI r1, 14
    JZ r1, rtq_n
    MOV r1, r8
    SHRI r1, 31
    JNZ r1, rtq_g               ; atras
    MOV r2, r3                  ; de frente: al costado, a lo sumo 3 cuartos de eso
    SHRI r2, 2
    SUB r3, r2
    SLT r3, r7
    LD r2, r0, RT_YA
    SHRI r2, 1
    XORI r2, 1
    AND r3, r2
    JZ r3, rtq_a
rtq_g:
    MOV r1, r6
    ADDI r1, 1
    POP lr
    RET
rtq_a:                          ; adelante: hace falta saber doblar para los dos lados
    LI r1, 1
    CALL rt_sabe
    JZ r1, sal_1
    LI r1, 2
    CALL rt_sabe
    XORI r1, 1
    ADD r1, r1
    POP lr
    RET
rtq_l:                          ; llego
    LI r1, str_rt6
    JMP rtq_f
rtq_n:                          ; mas cerca no puede
    LI r1, str_rb7
rtq_f:
    ST r0, r0, RB_GO
    CALL puts
    CALL rt_dist
    CALL putn
    LI r1, str_rb8
    CALL puts
    JMP rtq_0
rt_nom:                         ; r1 = cual -> su nombre
    LD r1, r1, rt_noms
    RET
rt_noms:    .word str_rt0, str_rt1, str_rt2
rt_sabe:                        ; r1 = cual -> r1 = 1 si ya la sabe ; (MI_N queda como estaba)
    PUSH lr
    LD r2, r0, MI_N
    PUSH r2
    CALL rt_nom
    CALL rb_pone
    CALL mi_lee
    CALL mi_busca
    POP r2
    ST r2, r0, MI_N
    POP lr
    RET
rt_meta:                        ; -> r1 = 1 y la marca puesta ; 0 = no hay mas
    PUSH lr
    ST r0, r0, CLOCK
    ST r0, r0, RB_AC
    ST r0, r0, RT_YA
    LD r1, r0, RT_NG
    ADDI r1, 1
    ST r1, r0, RT_NG
    LD r2, r0, RB_W
    JNZ r2, rt_marca
rtm_0:
    LI r1, str_rt5
    CALL puts
    CALL rb_lee
    LD r2, r0, RB_ON
    JZ r2, sal_0
    JZ r7, sal_0
    SEQI r7, 2
    JZ r7, rtm_0
    MOV r7, r1
    SHLI r7, 4
    LD r8, r0, TKN+1
    CALL rt_pone
rtm_1:
    LI r1, 1
    ST r1, r0, RB_GO
    POP lr
    RET

rt_usar:                        ; (rb_usar) usando una de las tres: hace lo que eligio, y elige lo que sigue
    LD r1, r0, MI_US
    JZ r1, rb_nada
    LD r1, r0, RB_P
    JZ r1, rtu_m
    ST r0, r0, RB_P
    CALL rt_hace
    LD r2, r0, RB_ON
    JZ r2, rb_eof
    LD r2, r0, RB_AC
    ADDI r2, 1
    ST r2, r0, RB_AC
    LD r3, r0, RT_YA
    ANDI r3, 1
    ST r3, r0, RT_YA
    LD r1, r0, RT_QU
    JNZ r1, rtu_1
    LD r1, r0, RB_X             ; adelante: se torcio (mas de 5 grados y un doceavo de lo que dobla cada rueda), o no avanzo lo que esperaba?
    ST r1, r0, RT_FX
    LD r2, r1, RT_T
    SHRI r2, 8
    DIVI r2, 12
    ADDI r2, 5
    LD r4, r0, RT_GI
    SLT r2, r4
    PUSH r2
    LD r1, r0, RB_D
    LD r2, r0, RB_Y
    CALL rt_dif
    POP r2
    LD r3, r0, RT_YA
    ANDI r3, 1
    JNZ r3, rtu_7
    OR r1, r2
    JZ r1, rtu_m
    LI r1, 1                    ; primero, cada rueda (una vez por meta)
    ST r1, r0, RT_RE
    ST r1, r0, RT_YA
    LI r1, str_rt9
    CALL puts
    JMP rtu_m
rtu_1:
    LD r1, r0, RT_RE            ; (esta ya la reviso)
    SEQI r1, 1
    ADD r1, r1
    ST r1, r0, RT_RE
    LD r1, r0, RB_D
    LD r2, r0, RB_Y
    CALL rt_dif
    JZ r1, rtu_m
    ST r0, r0, RT_T+254         ; (cambio una rueda: ir adelante hay que sacarlo de nuevo)
    CALL rt_graba
rtu_n:
    LI r1, str_rb6              ; no paso lo que esperaba
    JMP rb_texto
rtu_7:
    JZ r1, rtu_m
    JMP rtu_n
rtu_m:
    LD r1, r0, RT_FA
    JNZ r1, rt_olvida
    CALL rt_que
    MOV r2, r1
    SEQI r2, 3
    JZ r2, rtu_3
    ST r0, r0, RB_ON
    JMP rb_nada
rtu_3:
    LD r2, r0, RT_QU
    ST r1, r0, RT_QU
    SUB r2, r1
    JZ r2, rtu_4
    CALL rt_sabe                ; otra: si todavia no la sabe, o si esta cambio (hay que guardarla), termina, y empieza de nuevo sin apagar
    LD r2, r0, MI_CA
    SEQI r2, 0
    AND r1, r2
    JZ r1, rb_nada
    POP lr                      ; (tk_linea, mi_linea)
    POP lr
    JMP rt_va
rtu_4:
    CALL rt_fuerza
    JZ r1, rtu_5
    LD r1, r0, RT_QU            ; ninguna mejora: doblando, que siga adelante ; adelante, hasta aca llego
    JZ r1, rtu_6
    LD r1, r0, RT_YA
    ORI r1, 2
    ST r1, r0, RT_YA
    JMP rtu_m
rtu_6:
    LD r1, r0, RB_AC            ; (la marca muy cerca, y al costado: se aleja un poco, y vuelve)
    SLTI r1, 8
    JZ r1, rtu_8
    LD r1, r0, RB_T1
    SHRI r1, 1
    CALL rtf_3
    JMP rtu_5
rtu_8:
    LI r1, 99
    ST r1, r0, RB_AC
    JMP rtu_m
rtu_5:
    LI r1, 1
    ST r1, r0, RB_P
    ST r0, r0, TK_LEN
    LD r1, r0, RB_X
    CALL rb_num
    JMP rb_fin
rt_fuerza:                      ; (despues de rt_que) con que fuerza -> RB_X, RB_Y ; r1 = 0 si alguna mejora
    PUSH lr
    LD r1, r0, RT_QU
    LD r2, r0, RT_RE
    JZ r2, rtf_1
    LD r2, r0, RT_FX            ; revisando: la misma con que se torcio
    SEQI r1, 1
    JNZ r1, rtf_0
    LD r2, r2, RT_T
    ANDI r2, 255
rtf_0:
    MOV r1, r2
    CALL rtf_3
    JMP sal_0
rtf_3:                          ; r1 = la fuerza
    PUSH lr
    ST r1, r0, RB_X
    ST r1, r0, PQ_X
    CALL pq_corre
    ST r1, r0, RB_Y
    POP lr
    RET
rtf_1:
    JNZ r1, rtf_2
    CALL rt_lado
    SHRI r8, 4
    ST r8, r0, RB_OB
    POP lr
    JMP rb_elige
rtf_2:
    CALL rt_lado
    PUSH r7
    PUSH r8
    MOV r1, r6
    CALL rt_giro
    LD r2, r0, RT_BX
    ST r2, r0, RB_X
    LD r2, r0, RT_BM
    ST r2, r0, RB_Y
    POP r8
    POP r7
    SHRI r8, 31                 ; (si estaba de espaldas, cualquiera que la deje de frente ; si no, tiene que mejorar al menos un cuarto)
    JNZ r8, sal_0
    MOV r2, r7
    SHRI r2, 2
    SUB r7, r2
    SLT r1, r7
    XORI r1, 1
    POP lr
    RET

rt_sigue:                       ; (rb_empieza) a seguir, o a empezar
    LD r1, r0, RT_TM
    JNZ r1, rts_s
    LD r1, r0, RB_T1
    ST r1, r0, RT_TM
    LD r1, r0, RT_T+255         ; (lo que avanza por grado: se guarda con la tabla)
    ST r1, r0, RT_K
rts_s:
    CALL rt_que
    ST r1, r0, RT_QU
    SEQI r1, 3
    JZ r1, rt_va
    ST r0, r0, RB_ON
    JMP tk_pq
rt_va:                          ; la mision RT_QU: si la sabe, a usarla ; si no, a aprenderla
    CALL mg_trae                ; (por si una busqueda piso lo de tk68: si lo guardado esta roto, vuelve a la primera pregunta)
    LD r1, r0, RT_TM
    ST r1, r0, RB_T1
    LI r7, 1
    LD r1, r0, RT_QU
    JNZ r1, rtv_1
    LD r7, r0, RT_T+254         ; adelante: es de cuando las ruedas andaban asi?
    PUSH r7
    LI r1, 1
    ST r1, r0, RT_T+254
    CALL rt_par
    POP r7
rtv_1:
    PUSH r7
    LD r1, r0, RT_QU
    CALL rt_nom
    CALL rb_pone
    CALL mi_lee
    CALL mi_busca
    POP r7
    JZ r1, rtv_2
    JZ r7, rtv_4                ; (no: la olvida)
    ST r0, r0, RB_NM
    ST r0, r0, RB_TR
    JMP mi_usa
rtv_4:
    ST r0, r6, 0
    LI r1, 2
    CALL mi_dirs
rtv_2:
    LD r1, r0, RT_QU            ; (si es otra que la de la ultima vez, es la primera vez que prueba)
    ADDI r1, 1
    LD r2, r0, RT_UL
    ST r1, r0, RT_UL
    SUB r2, r1
    JZ r2, rtv_3
    ST r0, r0, RB_NM
    ST r0, r0, RB_TR
rtv_3:
    CALL rt_cual
    CALL puts
    JMP rbi_a
rt_par:                         ; con cual del otro motor va derecho: la que lo haria doblar lo mismo para el otro lado.  No prueba nada: sale de lo que ya sabe
    PUSH lr
    LI r1, 2
    LI r2, RT_I
    CALL rt_tabla
    LI r1, 1
    LI r2, RT_T
    CALL rt_tabla
    LI r9, 0                    ; r9 = la fuerza del izquierdo ; r12 = hasta donde hay pareja
    LI r12, 0
rtp_l:
    ADDI r9, 1
    LD r8, r9, RT_T
    LIW r6, 0x7FFFFFFF
    LI r5, 0
rtp_r:
    LD r1, r5, RT_I
    SUB r1, r8
    CALL rb_abs
    MOV r2, r1
    SLT r2, r6
    JZ r2, rtp_n
    MOV r6, r1
    MOV r7, r5
rtp_n:
    ADDI r5, 1
    LD r1, r0, RT_TM
    SLT r1, r5
    JZ r1, rtp_r
    MOV r1, r8
    SHRI r1, 5
    ADDI r1, 2
    SLT r1, r6
    JNZ r1, rtp_k
    MOV r12, r9
rtp_k:
    SHLI r8, 8
    OR r8, r7
    ST r8, r9, RT_T
    LD r1, r0, RT_TM
    SUB r1, r9
    JNZ r1, rtp_l
    ST r12, r0, RT_T
    ST r12, r0, RB_T1
    LD r1, r0, RT_K
    ST r1, r0, RT_T+255
    POP lr
rt_graba:                       ; la tabla, al disco
    LI r1, 2
    LI r2, RT_TS
    LI r3, RT_T
    LI r4, 1
    JMP mi_disco
str_rt0:    .str "adelante"
str_rt1:    .str "derecha"
str_rt2:    .str "izquierda"
str_rt3:    .str ": no se cuanto con cada fuerza.  A probar.\n"
str_rt4:    .str " (calculado)\n"
str_rt5:    .str "Meta: a que distancia, y hacia donde (grados: 0 = adelante ; 90 = derecha ; 270 = izquierda ; Enter = basta): "
str_rt6:    .str "(llegue: quede a "
str_rt9:    .str "(no me salio: pruebo cada rueda)\n"
.tope 0xBC00

; ---- tk71: el cuarto inventado (sector 103), y otras cosas del robot con dos motores ---------------------------------
.org 0xBE00, 0x6700
rt_mundo:                       ; (rt_accion) lo que pasa de verdad con RT_L y RT_D -> r1 = cuanto avanza, r2 = cuanto dobla ; es lo unico que lee los numeros del mundo
    PUSH lr
    LD r1, r0, RT_L
    LI r7, RB_WK
    CALL rt_rueda
    PUSH r1
    LD r1, r0, RT_D
    LI r7, RB_WC
    CALL rt_rueda
    POP r2                      ; r2 = lo que anda la rueda izquierda, r1 = la derecha
    MOV r3, r2
    ADD r3, r1
    SHRI r3, 1
    SUB r2, r1
    MOV r4, r2
    SHRI r4, 31
    JZ r4, rtw_1
    LI r1, 0
    SUB r1, r2
    MOV r2, r1
rtw_1:
    MULI r2, 3                  ; un grado y medio por paso de diferencia
    SHRI r2, 1
    LD r5, r0, RT_L
    JZ r5, rtw_2
    LD r5, r0, RT_D
    JZ r5, rtw_2
    JZ r4, rtw_2
    JZ r2, rtw_2
    LI r1, 360                  ; (con los dos: a la izquierda, 360 menos)
    SUB r1, r2
    MOV r2, r1
rtw_2:
    MOV r1, r3
    POP lr
    RET
rt_rueda:                       ; r1 = fuerza, r7 = donde estan k y el roce -> cuantos pasos anda ; y patina un poco (1 o 2 por ciento)
    LD r2, r7, 0
    MUL r1, r2
    LD r2, r7, 1
    MOV r3, r1
    SLT r3, r2
    JNZ r3, rtw_0
    SUB r1, r2
    SHRI r1, 3
    MOV r5, r1
    PUSH lr
    CALL rb_azar
    POP lr
    MOV r2, r5
    SHRI r2, 5
    ADDI r2, 1
    MOD r1, r2
    ADD r1, r5
    SHRI r2, 1
    SUB r1, r2
    RET
rtw_0:
    LI r1, 0
    RET
rt_inventa:                     ; (rb_inventa: numero 200 o mas) dos motores parecidos, y en el medio del cuarto
    LI r1, 1
    ST r1, r0, RT_ON
    ST r1, r0, RB_N
    ST r1, r0, RB_W
    LI r1, 60
    ST r1, r0, RB_T1
    CALL rb_azar
    MODI r1, 12
    ADDI r1, 15
    ST r1, r0, RB_WK
    CALL rb_azar
    MODI r1, 9
    ADDI r1, -4
    LD r2, r0, RB_WK
    ADD r1, r2
    ST r1, r0, RB_WC
    CALL rb_azar
    MODI r1, 90
    ST r1, r0, RB_WR
    CALL rb_azar
    MODI r1, 90
    ST r1, r0, RB_WJ
    LI r1, 7680
    ST r1, r0, RT_X
    SHRI r1, 1
    ST r1, r0, RT_Y
    JMP rbi_u
rt_marca:                       ; (rt_meta ; r1 = cual) una marca al azar en el cuarto
    MOV r2, r1
    SEQI r2, RB_CAM
    JZ r2, rtk_1
    CALL rb_azar
    ANDI r1, 2
    LD r2, r1, RB_WK
    ADDI r2, 5
    ST r2, r1, RB_WK
    LI r1, str_rt7
    CALL puts
    LD r1, r0, RT_NG
rtk_1:
    SLTI r1, RB_MET+1
    JZ r1, sal_x
rtk_2:
    CALL rb_azar
    MODI r1, 860
    ADDI r1, 50
    SHLI r1, 4
    ST r1, r0, RT_MX
    CALL rb_azar
    MODI r1, 400
    ADDI r1, 40
    SHLI r1, 4
    ST r1, r0, RT_MY
    CALL rt_dist
    MOV r2, r1
    SLTI r2, 60
    JNZ r2, rtk_2
    PUSH r1
    SHLI r1, 4
    CALL rt_radio
    LI r1, str_rbh
    CALL puts
    POP r1
    CALL putn
    LI r1, str_rt8
    CALL puts
    CALL rt_dibuja
    JMP rtm_1
rt_dibuja:                      ; el cuarto visto de arriba (960 x 480 pasos): R mira para ^ > v <
    PUSH lr
    LI r3, RT_X
    CALL rt_celda
    MOV r5, r1
    LI r3, RT_MX
    CALL rt_celda
    MOV r6, r1
    LI r9, 13
rtj_f:
    LI r8, 0
rtj_c:
    LI r1, 45
    MOV r2, r9
    SEQI r2, 13
    JNZ r2, rtj_p
    JZ r9, rtj_p
    LI r1, 124
    JZ r8, rtj_p
    MOV r2, r8
    SEQI r2, 61
    JNZ r2, rtj_p
    LI r1, 32
    MOV r3, r9
    SHLI r3, 6
    ADD r3, r8
    MOV r2, r3
    SUB r2, r6
    JNZ r2, rtj_1
    LI r1, 77
rtj_1:
    SUB r3, r5
    JNZ r3, rtj_p
    LD r1, r0, RT_H
    ADDI r1, 45
    MODI r1, 360
    DIVI r1, 90
    LD r1, r1, rtj_t
rtj_p:
    CALL putc
    ADDI r8, 1
    MOV r2, r8
    SEQI r2, 62
    JZ r2, rtj_c
    CALL putnl
    ADDI r9, -1
    MOV r2, r9
    ADDI r2, 1
    JNZ r2, rtj_f
    POP lr
    RET
rtj_t:      .word 94, 62, 118, 60
rt_celda:                       ; r3 = donde estan x, y -> r1 = renglon (1 a 12) * 64 + columna (1 a 60) ; afuera del cuarto, el borde
    LD r1, r3, 0
    MOV r2, r1
    SHRI r2, 31
    JZ r2, rtc_1
    LI r1, 0
rtc_1:
    SHRI r1, 8
    MOV r2, r1
    SLTI r2, 60
    JNZ r2, rtc_2
    LI r1, 59
rtc_2:
    LD r2, r3, 1
    MOV r4, r2
    SHRI r4, 31
    JZ r4, rtc_3
    LI r2, 0
rtc_3:
    DIVI r2, 640
    MOV r4, r2
    SLTI r4, 12
    JNZ r4, rtc_4
    LI r2, 11
rtc_4:
    SHLI r2, 6
    ADD r1, r2
    ADDI r1, 65
    RET
rt_tabla:                       ; r1 = cual de las misiones, r2 = donde: lo que da con cada fuerza
    PUSH lr
    ST r2, r0, RT_P
    CALL rt_nom
    CALL rb_pone
    CALL mi_lee
    CALL mi_busca
    LI r1, 1
    CALL mi_datos
    LI r1, CA_REG
    LI r2, MI_BUF
    CALL mt_volver
    LI r1, 1
    ST r1, r0, TK_NIN
    LI r1, NMIS
    ST r1, r0, P_MIS
    ST r0, r0, PQ_X
rtt_l:
    CALL pq_corre
    LD r2, r0, PQ_X
    LD r3, r0, RT_P
    ADD r3, r2
    ST r1, r3, 0
    ADDI r2, 1
    ST r2, r0, PQ_X
    LD r1, r0, RT_TM
    SLT r1, r2
    JZ r1, rtt_l
    POP lr
    RET
str_rt7:    .str "(le cambiaron una rueda, y no le avisan)\n"
str_rt8:    .str " pasos\n"
.tope 0xBF00

; =====================================================================
;  tk70: MEDIR CON ERROR.  Si ninguna regla da justo con todos los ejemplos, quiza son medidas: busca la cuenta mas sencilla que pasa a T o menos de
;  todos, con el T mas chico que alcanza, y pregunta si los numeros pueden errar un poco.  Si dice que si, los limpia (cada salida pasa a ser lo que da
;  esa cuenta) y sigue lo de siempre: el que encuentra, muestra y comprueba la regla es el buscador, con los ejemplos ya limpios.
;     Se trae del disco (sectores 92 a 94) a 0xC400 cuando hace falta: ahi, fuera de una busqueda, no hay nada.
;     y = (P*B + R) div Q, con B = a, a*a, a div s, a*b ; con un piso en 0 (lo que no se mueve), un tope, o dos rectas ; o (P*a - s)*b
; =====================================================================
.equ AJD,      0xC800
.equ AJ_Y,     0xC800           ; lo medido (32 lugares cada tabla)
.equ AJ_Z,     0xC820           ; lo que se ajusta: lo medido, o lo medido + s*b
.equ AJ_A,     0xC840           ; a (al reves si baja: el mayor menos a), o a*b
.equ AJ_E,     0xC860           ; b
.equ AJ_B,     0xC880           ; la base de la recta
.equ AJ_TL,    0xC8A0           ; cuanto puede errar cada uno
.equ AJ_S,     0xC8C0           ; los que dan mas de 0, de menor a mayor
.equ AJ_C,     0xC8E0           ; lo que da la cuenta
.equ AJ_C2,    0xC900
.equ AJ_C3,    0xC920
.equ AJ_N,     0xC940           ; cuantos dan mas de 0
.equ AJ_T1,    0xC941           ; el T que se prueba, y si ademas crece con la medida (T * y / 128)
.equ AJ_P1,    0xC942
.equ AJ_MX,    0xC943           ; la mayor medida, y la distancia a la menor
.equ AJ_RA,    0xC944
.equ AJ_BA,    0xC945           ; 1 = baja
.equ AJ_TX,    0xC946           ; el T de la mayor
.equ AJ_I0,    0xC947           ; aj_linea: desde cual, hasta cual, y el Q mayor
.equ AJ_I1,    0xC948
.equ AJ_QM,    0xC949
.equ AJ_PH,    0xC94A
.equ AJ_W,     0xC94B
.equ AJ_LO,    0xC94C
.equ AJ_HI,    0xC94D
.equ AJ_Q,     0xC94E           ; lo que encontro (R + AJ_CE)
.equ AJ_PP,    0xC94F
.equ AJ_R,     0xC950
.equ AJ_I,     0xC951
.equ AJ_SS,    0xC952
.equ AJ_SR,    0xC953
.equ AJ_FO,    0xC954           ; que forma: 0 = de a escalones ; 1 = una recta ; 2 = con un tope ; 3 y 4 = la mayor y la menor de dos rectas
.equ AJ_CU,    0xC955           ; la cuenta de la base, como la escribe tk55 (0 = a, 8 = a*a, 24 = a*b)
.equ AJ_M,     0xC956           ; el tope
.equ AJ_AM,    0xC957           ; el mayor a
.equ AJ_L1,    0xC958           ; la primera de las dos rectas (Q, P, R)
.equ AJ_IL,    0xC95B           ; entre que y que puede estar R: cualquiera, o 0
.equ AJ_IH,    0xC95C
.equ AJ_EX,    0xC95D           ; el ejemplo que se deja afuera
.equ AJ_MT,    0xC95E           ; hasta que T
.equ AJ_CE,    0x40000000       ; el cero (todo es sin signo)
.org 0xC400, 0x5C00
aj_ajusta:                      ; (aj_trae ; lr esta en la pila) -> r1 = 0: los ejemplos quedaron limpios, y AJ_T dice cuanto erran
    LD r1, r0, TK_NIN
    SLTI r1, 3
    JZ r1, sal_1
    LD r1, r0, AJ_T             ; hacen falta 5 (4 si ya se sabe que erran)
    SEQI r1, 0
    ADDI r1, 4
    LD r2, r0, TK_K
    SLT r2, r1
    JNZ r2, sal_1
    LI r1, 1                    ; (lo que sigue, sector 64)
    LI r2, 64
    LI r3, 0xC700
    LI r4, 1
    CALL mi_disco
    LIW r1, 0xFFFFFFFF
    ST r1, r0, AJ_EX            ; (ninguno afuera)
    CALL aj_carga
    LD r1, r0, AJ_N
    SLTI r1, 3
    JNZ r1, sal_1
    JMP aj_t0

aj_carga:                       ; los ejemplos (menos AJ_EX), en orden ; si bajan, a al reves
    LD r10, r0, TK_K
    LD r11, r0, TK_NIN
    LI r9, 0
    LI r8, MGEN+4
    LI r7, 0                    ; r7, r6 = la mayor y la menor medida ; r5 = el mayor a
    LIW r6, 0x7FFFFFFF
    LI r5, 0
ajc_l:
    LD r1, r8, 0
    LI r2, 1
    MOV r3, r11
    SEQI r3, 1
    JNZ r3, ajc_1
    ADDI r8, 1
    LD r2, r8, 0
    MUL r1, r2
ajc_1:
    ST r1, r9, AJ_A
    ST r2, r9, AJ_E
    MOV r3, r5
    SLT r3, r1
    JZ r3, ajc_2
    MOV r5, r1
ajc_2:
    LD r1, r8, 1
    ADDI r8, 2
    ST r1, r9, AJ_Y
    MOV r3, r7
    SLT r3, r1
    JZ r3, ajc_3
    MOV r7, r1
ajc_3:
    MOV r3, r1
    SLT r3, r6
    JZ r3, ajc_4
    MOV r6, r1
ajc_4:
    ADDI r9, 1
    MOV r1, r9
    SUB r1, r10
    JNZ r1, ajc_l
    ST r5, r0, AJ_AM
    ST r7, r0, AJ_MX
    SUB r7, r6
    ST r7, r0, AJ_RA
    ST r0, r0, AJ_BA
ajo_0:                          ; en orden, sin los que dan 0
    LI r9, 0
    LI r8, 0
ajo_l:
    LD r1, r9, AJ_Y
    JZ r1, ajo_n
    LD r1, r0, AJ_EX
    SUB r1, r9
    JZ r1, ajo_n
    MOV r7, r8
    LD r4, r9, AJ_A
ajo_c:
    JZ r7, ajo_p
    LD r2, r7, AJ_S-1
    LD r3, r2, AJ_A
    MOV r1, r4
    SLT r1, r3
    JZ r1, ajo_p
    ST r2, r7, AJ_S
    ADDI r7, -1
    JMP ajo_c
ajo_p:
    ST r9, r7, AJ_S
    ADDI r8, 1
ajo_n:
    ADDI r9, 1
    MOV r1, r9
    SUB r1, r10
    JNZ r1, ajo_l
    ST r8, r0, AJ_N
    JZ r8, ajo_f
    MOV r1, r11                 ; baja? (una entrada): se mira al reves
    SEQI r1, 1
    JZ r1, ajo_f
    LD r1, r0, AJ_S
    LD r1, r1, AJ_Y
    LD r2, r8, AJ_S-1
    LD r2, r2, AJ_Y
    SLT r2, r1
    JZ r2, ajo_f
    ST r2, r0, AJ_BA
ajb_l:
    ADDI r9, -1
    LD r1, r9, AJ_A
    MOV r2, r5
    SUB r2, r1
    ST r2, r9, AJ_A
    JNZ r9, ajb_l
    JMP ajo_0
ajo_f:
    RET

aj_t0:                          ; ---- el T mas chico que alcanza
    LD r1, r0, AJ_P
    ST r1, r0, AJ_P1
    LI r2, AJ_TM                ; (hasta que T ; corrigiendo una que ya sabia, uno mas que el que tenia: si no, se conforma con cualquier cosa)
    LD r3, r0, MI_US
    LD r1, r0, AJ_T
    MUL r3, r1
    JZ r3, aj_t3
    MOV r2, r1
    ADDI r2, 1
aj_t3:
    ST r2, r0, AJ_MT
    JNZ r1, aj_t1
    LI r1, 1
aj_t1:
    ST r1, r0, AJ_T1
aj_tl:
    LD r2, r0, AJ_MX
    CALL aj_tole
    ST r1, r0, AJ_TX
    LD r2, r0, AJ_T             ; (lo que puede errar tiene que ser poco al lado de lo que cambian: la octava parte ; si ya se sabe, la cuarta)
    SEQI r2, 0
    ADDI r2, 2
    SHL r1, r2
    LD r2, r0, AJ_RA
    SLT r2, r1
    JNZ r2, aj_menos
    CALL aj_tes
    CALL aj_formas
    JZ r1, aj_ok
    LD r1, r0, AJ_T1            ; (dos rectas es mucho mas facil: solo cuando las sencillas no salen ni con un T mas)
    ADDI r1, -1
    JZ r1, aj_tn
    ST r1, r0, AJ_T1
    CALL aj_tes
    CALL aj_dos
    JZ r1, aj_ok
    LD r1, r0, AJ_T1
    ADDI r1, 1
    ST r1, r0, AJ_T1
aj_tn:
    LD r1, r0, AJ_P1
    XORI r1, 1
    ST r1, r0, AJ_P1
    JNZ r1, aj_tl
    LD r1, r0, AJ_T1
    ADDI r1, 1
    ST r1, r0, AJ_T1
    LD r2, r0, AJ_MT
    SLT r2, r1
    JNZ r2, aj_menos
    LD r2, r0, AJ_N             ; (con n que dan mas de 0, T hasta n - 2)
    ADDI r2, -1
    SLT r1, r2
    JNZ r1, aj_tl
    JMP aj_menos
aj_tes:
    PUSH lr
    LD r9, r0, TK_K
aj_te:
    ADDI r9, -1
    LD r2, r9, AJ_Y
    CALL aj_tole
    ST r1, r9, AJ_TL
    JNZ r9, aj_te
    LD r9, r0, AJ_EX            ; (el que queda afuera, cualquier cosa ; sin ninguno, un lugar que no se usa)
    LIW r1, 0x100000
    ST r1, r9, AJ_TL
    POP lr
    RET
aj_tole:                        ; r2 = una medida -> r1 = cuanto puede errar (con AJ_T1, AJ_P1)
    LD r3, r0, AJ_T1
    LD r1, r0, AJ_P1
    MUL r1, r3
    MUL r1, r2
    SHRI r1, 7
    ADD r1, r3
    RET

aj_ok:
    LD r1, r0, AJ_T
    JNZ r1, ajk_s               ; (ya se sabia)
    LD r9, r0, TK_K             ; da justo con todos? (una de las formas sencillas, con menos ejemplos de los que pide el buscador): no hay nada que preguntar
    LI r8, 0
aju_j:
    ADDI r9, -1
    LD r1, r9, AJ_C
    LD r2, r9, AJ_Y
    SEQ r1, r2
    ADD r8, r1
    JNZ r9, aju_j
    LD r1, r0, TK_K
    SUB r1, r8
    JZ r1, aju_0
    SEQI r1, 1                  ; con todos menos uno: ese estara mal escrito (tk64), no es que erren
    JNZ r1, sal_x
    LI r1, str_aj1
    CALL puts
    LD r1, r0, AJ_TX
    CALL putn
    LI r1, str_aj2
    CALL puts
    CALL tk_linea
rb_s9:
    MOV r2, r1
    ADDI r1, 1
    JZ r1, sal_1
    JZ r2, ajk_n
    ST r0, r0, AJ_SX
    ST r0, r0, AJ_SY
    LD r1, r0, TKB
    ORI r1, 32
    SEQI r1, 115
    JNZ r1, ajk_s
ajk_n:
    LI r1, 1                    ; no: son justos (no se pregunta mas)
    ST r1, r0, AJ_NO
    POP lr
    RET
ajk_s:                          ; si: cada salida pasa a ser lo que da la cuenta
    LD r1, r0, AJ_T1
    ST r1, r0, AJ_T
    LD r1, r0, AJ_P1
    ST r1, r0, AJ_P
    LI r9, 0
    LD r8, r0, TK_NIN
    MOV r7, r8
    ADDI r7, 1
    ADDI r8, MGEN+4
ajk_l:
    LD r1, r9, AJ_C
    ST r1, r8, 0
    ADD r8, r7
    ADDI r9, 1
    LD r1, r0, TK_K
    SUB r1, r9
    JNZ r1, ajk_l
aju_0:                          ; ---- y la cuenta ya es la regla: se instala como las deducidas de tk55 y tk56 ; si no se puede, la busca el de siempre
    CALL tkb_ini
    CALL cr_cero
    LI r1, 1                    ; (una segunda opinion no diria nada: los ejemplos limpios salen de esta)
    ST r1, r0, PQ_2A
    LD r1, r0, AJ_FO
    JZ r1, sal_0
    SLTI r1, 3
    JZ r1, aju_2
    LI r7, SI_B
    CALL aj_exp
    LI r7, SI_B+7               ; la otra parte, una constante
    LI r1, 1
    ST r1, r7, 4
    LI r1, 3
    ST r1, r7, 1
    ST r0, r7, 0
    ST r0, r7, 2
    ST r0, r7, 3
    ST r0, r7, 5
    ST r0, r7, 6
    LD r1, r0, AJ_FO
    SEQI r1, 2
    JNZ r1, aju_t
    LI r2, SI_MX                ; piso en 0: si alguno dio 0, si es (P*a - s)*b, o si la recta empieza por debajo
    LD r1, r0, AJ_N
    LD r3, r0, TK_K
    SLT r1, r3
    LD r3, r0, AJ_SR
    OR r1, r3
    JNZ r1, aju_s
    LD r1, r0, AJ_BA
    JNZ r1, aju_1
    LD r1, r0, AJ_R
    LIW r3, AJ_CE
    SLT r1, r3
    JNZ r1, aju_s
aju_1:                          ; una recta sola
    LI r1, SI_B
    CALL si_cb
    CALL fr_inst
    JNZ r1, sal_0
    LI r1, FR_B
    LI r3, 7
    LI r5, 12
    JMP aju_f
aju_t:
    LD r1, r0, AJ_M
    LD r2, r0, AJ_N             ; tk71: si alguno dio 0, o la recta empieza por debajo, hace falta tambien el piso
    LD r3, r0, TK_K
    SLT r2, r3
    LD r3, r0, AJ_R
    LIW r4, AJ_CE
    SLT r3, r4
    OR r2, r3
    JNZ r2, aj_tp
    ST r1, r7, 6
    LI r2, SI_MN
    JMP aju_s
aju_2:                          ; dos rectas
    LI r7, SI_B+7
    CALL aj_exp
    LI r1, AJ_L1
    LI r2, AJ_Q
    LI r3, 3
    CALL copiar
    LI r7, SI_B
    CALL aj_exp
    LI r2, SI_MX
    LD r1, r0, AJ_FO
    SEQI r1, 3
    JNZ r1, aju_s
    LI r2, SI_MN
aju_s:
    ST r2, r0, SI_B+14
    ST r0, r0, SI_B+15
    CALL si_inst
    JNZ r1, sal_0
    LI r1, SI_B
    LI r3, 16
    LI r5, 13
aju_f:
    ST r5, r0, TK_MET
    LI r2, FR_V
    CALL copiar
    LI r1, 0
    POP lr                      ; (no vuelve a aj_buscar, que buscaria: a quien lo llamo)
    POP lr
    RET
aj_exp:                         ; la recta AJ_Q, AJ_PP, AJ_R, como la escribe tk55: r7 = T, S, signo, m, d, c, K:  y = S + K +/- (m*T + c) div d
    LD r1, r0, AJ_CU
    ST r1, r7, 0
    LI r1, 3
    LD r2, r0, AJ_SR
    JZ r2, ajy_0
    LI r1, 0                    ; S = b, por -s
    SUB r1, r2
    SHLI r1, 16
    ORI r1, 1
ajy_0:
    ST r1, r7, 1
    LD r3, r0, AJ_BA
    ST r3, r7, 2
    LD r4, r0, AJ_PP
    ST r4, r7, 3
    LD r5, r0, AJ_Q
    ST r5, r7, 4
    LD r1, r0, AJ_R
    LIW r2, AJ_CE
    SUB r1, r2
    JZ r3, ajy_1
    LD r2, r0, AJ_AM
    MUL r2, r4
    ADD r1, r2
ajy_1:
    LIW r6, 65536               ; (para dividir sin signo)
    MOV r2, r6
    MUL r2, r5
    ADD r1, r2
    MOV r2, r1
    DIV r2, r5
    MOV r4, r2
    MUL r4, r5
    SUB r1, r4                  ; r1 = el resto
    SUB r2, r6
    ST r2, r7, 6
    JZ r3, ajy_2
    MOV r2, r5
    ADDI r2, -1
    SUB r2, r1
    MOV r1, r2
ajy_2:
    ST r1, r7, 5
    RET

aj_formas:                      ; ---- de la mas sencilla a la menos -> r1 = 0: AJ_C es lo que da una que vale
    PUSH lr
    ST r0, r0, AJ_SR
    LI r1, 1
    ST r1, r0, AJ_FO
    LD r1, r0, TK_NIN           ; a, o a*b
    ADDI r1, -1
    MULI r1, 24
    ST r1, r0, AJ_CU
    LI r13, 1
    CALL aj_base
    LI r1, 12
    CALL aj_una
    JZ r1, sal_x
    LD r1, r0, TK_NIN
    SEQI r1, 1
    JZ r1, ajf_2
    LI r1, 2
    ST r1, r0, AJ_FO
    CALL aj_tope
    JZ r1, sal_x
    LD r1, r0, AJ_BA
    JNZ r1, sal_x
    LI r13, 0                   ; a*a
    CALL aj_base
    LI r1, 1
    ST r1, r0, AJ_FO
    LI r1, 8
    ST r1, r0, AJ_CU
    LI r1, 120                  ; (sin nada suelto)
    CALL aj_cero
    JZ r1, sal_x
    ST r0, r0, AJ_CU
    ST r0, r0, AJ_FO            ; de a escalones: a div s
    LI r1, 2
ajf_s:
    ST r1, r0, AJ_SS
    MOV r13, r1
    CALL aj_base
    LI r1, 1
    CALL aj_cero
    JZ r1, sal_x
    LD r1, r0, AJ_SS
    ADDI r1, 1
    MOV r2, r1
    SEQI r2, 9
    JZ r2, ajf_s
    JMP sal_1
aj_dos:                         ; dos rectas (una entrada): la mayor, o la menor
    PUSH lr
    LD r1, r0, TK_NIN
    ADDI r1, -1
    JNZ r1, sal_x
    CALL aj_libre
    ST r0, r0, AJ_CU
    LI r13, 1
    CALL aj_base
    LD r1, r0, AJ_N
    SLTI r1, 6
    JNZ r1, sal_x
    LI r1, 3
ajw_l:
    ST r1, r0, AJ_I
    ST r1, r0, AJ_I1
    ST r0, r0, AJ_I0
    LI r1, 12
    ST r1, r0, AJ_QM
    CALL aj_linea
    JNZ r1, ajw_n
    LI r1, AJ_Q
    LI r2, AJ_L1
    LI r3, 3
    CALL copiar
    LI r4, AJ_C2
    CALL aj_llena
    LD r1, r0, AJ_I
    ST r1, r0, AJ_I0
    LD r1, r0, AJ_N
    ST r1, r0, AJ_I1
    CALL aj_linea
    JNZ r1, ajw_n
    LI r4, AJ_C3
    CALL aj_llena
    LI r1, 3
    ST r1, r0, AJ_FO
    LI r13, 1
    CALL aj_junta
    JZ r1, sal_x
    LI r1, 4
    ST r1, r0, AJ_FO
    LI r13, 0
    CALL aj_junta
    JZ r1, sal_x
ajw_n:
    LD r1, r0, AJ_I
    ADDI r1, 1
    LD r2, r0, AJ_N
    ADDI r2, -2
    SUB r2, r1
    JNZ r2, ajw_l
    JMP sal_1
ajf_2:                          ; dos entradas: (P*a - s)*b
    LI r1, 1
ajr_l:
    ST r1, r0, AJ_SR
    LI r1, 1
    CALL aj_cero
    JZ r1, sal_x
    LD r1, r0, AJ_SR
    ADDI r1, 1
    MOV r2, r1
    SLTI r2, 41
    JNZ r2, ajr_l
    JMP sal_1

aj_base:                        ; AJ_B = a div r13, o a*a (r13 = 0) ; AJ_Z = lo medido
    LD r9, r0, TK_K
ajx_l:
    ADDI r9, -1
    LD r1, r9, AJ_Y
    ST r1, r9, AJ_Z
    LD r1, r9, AJ_A
    JNZ r13, ajx_1
    MUL r1, r1
    JMP ajx_2
ajx_1:
    DIV r1, r13
ajx_2:
    ST r1, r9, AJ_B
    JNZ r9, ajx_l
    RET

aj_una:                         ; una sola recta (Q hasta r1) por todos los que dan mas de 0: 4, o 3 y alguno que da 0
    PUSH lr
    LD r2, r0, AJ_N
    LD r3, r0, TK_K
    MOV r4, r2
    SLT r4, r3
    ADD r2, r4
    SLTI r2, 4
    JNZ r2, sal_x
    ST r1, r0, AJ_QM
    CALL aj_libre
    LD r1, r0, AJ_QM
    CALL aj_todos
    JNZ r1, sal_x
    LI r4, AJ_C
    CALL aj_llena
    CALL aj_vale
    POP lr
    RET
aj_fija:
    LIW r1, AJ_CE
    ST r1, r0, AJ_IL
    JMP aj_lib2
aj_libre:
    ST r0, r0, AJ_IL
    LIW r1, 0xFFFFFFFF
aj_lib2:
    ST r1, r0, AJ_IH
    RET
aj_todos:                       ; (r1 = el Q mayor)
    ST r1, r0, AJ_QM
    ST r0, r0, AJ_I0
    LD r1, r0, AJ_N
    ST r1, r0, AJ_I1
    JMP aj_linea

aj_cero:                        ; y = P*B div Q - AJ_SR*b, sin nada suelto, con Q hasta r1 (5 que dan mas de 0)
    PUSH lr
    ST r1, r0, AJ_QM
    LD r1, r0, AJ_N
    SLTI r1, 5
    JNZ r1, sal_x
    LD r9, r0, TK_K
    LD r5, r0, AJ_SR
ajz_l:
    ADDI r9, -1
    LD r1, r9, AJ_E
    MUL r1, r5
    LD r2, r9, AJ_Y
    ADD r1, r2
    ST r1, r9, AJ_Z
    JNZ r9, ajz_l
    CALL aj_fija
    LD r1, r0, AJ_QM
    CALL aj_todos
    JNZ r1, sal_x
    LI r4, AJ_C
    CALL aj_llena
    LD r9, r0, TK_K
    LD r5, r0, AJ_SR
ajz_m:
    ADDI r9, -1
    LD r1, r9, AJ_E
    MUL r1, r5
    LD r2, r9, AJ_C
    MOV r3, r2
    SLT r3, r1
    SUB r2, r1
    JZ r3, ajz_1
    LI r2, 0
ajz_1:
    ST r2, r9, AJ_C
    JNZ r9, ajz_m
    CALL aj_vale
    POP lr
    RET

aj_tope:                        ; los de arriba, todos iguales (a T): el tope ; los demas, una recta
    PUSH lr
    LD r1, r0, AJ_N
    ADDI r1, -2
ajp_l:
    ST r1, r0, AJ_I
    SLTI r1, 2
    JNZ r1, sal_x
    CALL aj_libre
    LD r1, r0, AJ_I             ; (con dos solos por debajo, una que pase por 0)
    SEQI r1, 2
    JZ r1, ajp_0
    CALL aj_fija
ajp_0:
    LI r6, 0                    ; r6, r7 = la mayor y la menor de los de arriba
    LIW r7, 0x7FFFFFFF
    LD r9, r0, AJ_I
ajp_e:
    LD r5, r9, AJ_S
    LD r1, r5, AJ_Y
    MOV r2, r6
    SLT r2, r1
    JZ r2, ajp_a
    MOV r6, r1
ajp_a:
    MOV r2, r1
    SLT r2, r7
    JZ r2, ajp_b
    MOV r7, r1
ajp_b:
    ADDI r9, 1
    LD r1, r0, AJ_N
    SUB r1, r9
    JNZ r1, ajp_e
    MOV r1, r6
    SUB r1, r7
    LD r2, r5, AJ_TL
    ADD r2, r2
    SLT r2, r1
    JNZ r2, sal_1
    ADD r6, r7
    SHRI r6, 1
    ST r6, r0, AJ_M
    LD r9, r0, TK_K
ajp_m:
    ADDI r9, -1
    ST r6, r9, AJ_C3
    JNZ r9, ajp_m
    ST r0, r0, AJ_I0
    LD r1, r0, AJ_I
    ST r1, r0, AJ_I1
    LI r1, 12
    ST r1, r0, AJ_QM
    CALL aj_linea
    JNZ r1, ajp_n
    LI r4, AJ_C2
    CALL aj_llena
    LI r13, 0
    CALL aj_junta
    JZ r1, sal_x
ajp_n:
    LD r1, r0, AJ_I
    ADDI r1, -1
    JMP ajp_l

aj_llena:                       ; (r4 = donde) (P*B + R) div Q, y 0 si da menos
    LD r9, r0, TK_K
    LD r5, r0, AJ_PP
    LD r6, r0, AJ_R
    LD r7, r0, AJ_Q
    LIW r8, AJ_CE
    ADD r4, r9
ajl_l:
    ADDI r9, -1
    ADDI r4, -1
    LD r1, r9, AJ_B
    MUL r1, r5
    ADD r1, r6
    MOV r2, r1
    SLT r2, r8
    SUB r1, r8
    JZ r2, ajl_1
    LI r1, 0
ajl_1:
    DIV r1, r7
    ST r1, r4, 0
    JNZ r9, ajl_l
    RET

aj_junta:                       ; AJ_C = la mayor (r13 = 1) o la menor (0) de AJ_C2 y AJ_C3 -> r1 = 0 si vale
    LD r9, r0, TK_K
ajm_l:
    ADDI r9, -1
    LD r1, r9, AJ_C2
    LD r2, r9, AJ_C3
    MOV r3, r1
    SLT r3, r2
    XOR r3, r13
    JNZ r3, ajm_1
    MOV r1, r2
ajm_1:
    ST r1, r9, AJ_C
    JNZ r9, ajm_l
aj_vale:                        ; -> r1 = 0 si AJ_C queda a T o menos de todo lo medido
    LD r9, r0, TK_K
ajv_l:
    ADDI r9, -1
    LD r1, r9, AJ_C
    LD r2, r9, AJ_Y
    SUB r1, r2
    LD r2, r9, AJ_TL
    ADD r1, r2
    ADD r2, r2
    SLT r2, r1
    JNZ r2, aj_no
    JNZ r9, ajv_l
    LI r1, 0
    RET

aj_linea:                       ; ---- y = (P*B + R) div Q a T o menos de AJ_S[I0 .. I1), con el Q mas chico, y el P que deja mas lugar -> r1 = 0
    LD r1, r0, AJ_I0
    LD r12, r1, AJ_S            ; r12, r13 = el primero y el ultimo ; r10 = lo que cambia la base
    LD r1, r0, AJ_I1
    LD r13, r1, AJ_S-1
    LD r10, r13, AJ_B
    LD r1, r12, AJ_B
    SUB r10, r1
    JZ r10, aj_no
    LI r11, 1                   ; r11 = Q
aji_q:
    LD r1, r13, AJ_Z
    LD r2, r12, AJ_Z
    SUB r1, r2
    LD r2, r13, AJ_TL
    LD r3, r12, AJ_TL
    ADD r2, r3
    ADDI r2, 1
    MOV r3, r1
    SUB r3, r2                  ; r3, r2 = lo menos y lo mas que puede cambiar la salida
    ADD r2, r1
    MOV r4, r2
    SHRI r4, 31
    JNZ r4, aj_no
    MOV r4, r3
    SHRI r4, 31
    JZ r4, aji_1
    LI r3, 0
aji_1:
    MUL r3, r11
    DIV r3, r10
    MOV r8, r3                  ; r8 = P
    MUL r2, r11
    DIV r2, r10
    ADDI r2, 1
    MOV r1, r2                  ; (si son muchos, los 64 del medio)
    SUB r1, r8
    SHRI r1, 6
    JZ r1, aji_2
    ADD r2, r8
    SHRI r2, 1
    MOV r8, r2
    ADDI r8, -32
    ADDI r2, 32
aji_2:
    ST r2, r0, AJ_PH
    ST r0, r0, AJ_W
aji_p:
    LD r6, r0, AJ_IL            ; r6, r7 = entre que y que puede estar R
    LD r7, r0, AJ_IH
    LD r9, r0, AJ_I0
aji_e:
    LD r5, r9, AJ_S
    LD r1, r5, AJ_B
    MUL r1, r8
    LIW r2, AJ_CE
    SUB r2, r1
    LD r3, r5, AJ_Z
    MUL r3, r11
    ADD r2, r3
    LD r3, r5, AJ_TL
    MUL r3, r11
    MOV r1, r2
    SUB r1, r3
    ADD r2, r3
    ADD r2, r11
    ADDI r2, -1
    MOV r3, r6
    SLT r3, r1
    JZ r3, aji_a
    MOV r6, r1
aji_a:
    MOV r3, r2
    SLT r3, r7
    JZ r3, aji_b
    MOV r7, r2
aji_b:
    MOV r3, r7
    SLT r3, r6
    JNZ r3, aji_n
    ADDI r9, 1
    LD r1, r0, AJ_I1
    SUB r1, r9
    JNZ r1, aji_e
    MOV r1, r7
    SUB r1, r6
    ADDI r1, 1
    LD r2, r0, AJ_W
    SLT r2, r1
    JZ r2, aji_n
    ST r1, r0, AJ_W
    ST r8, r0, AJ_PP
    ST r6, r0, AJ_LO
    ST r7, r0, AJ_HI
aji_n:
    ADDI r8, 1
    LD r1, r0, AJ_PH
    SLT r1, r8
    JZ r1, aji_p
    LD r1, r0, AJ_W
    JNZ r1, aji_s
    ADDI r11, 1
    LD r1, r0, AJ_QM
    SLT r1, r11
    JZ r1, aji_q
aj_no:
    LI r1, 1
    RET
aji_s:
    ST r11, r0, AJ_Q
    LD r1, r0, AJ_LO            ; R = 0 si puede ; si no, el medio
    LD r2, r0, AJ_HI
    LIW r3, AJ_CE
    MOV r4, r3
    SLT r4, r1
    MOV r5, r2
    SLT r5, r3
    OR r4, r5
    JZ r4, aji_r
    ADD r1, r2
    SHRI r1, 1
    MOV r3, r1
aji_r:
    ST r3, r0, AJ_R
    LI r1, 0
    RET

.tope 0xC700

.org 0xC700, 0x4000             ; (sector 64)
aj_menos:                       ; ya se sabe que erran, y ninguna pasa cerca de todos: y sin uno?  (una medida equivocada): con 6 o mas, el que hay que sacar
    LD r1, r0, AJ_T
    JZ r1, sal_1
    LD r1, r0, AJ_N
    SLTI r1, 6
    JNZ r1, sal_1
    LD r1, r0, AJ_P
    ST r1, r0, AJ_P1
    LD r1, r0, AJ_T
aje_t:
    ST r1, r0, AJ_T1
    LD r1, r0, TK_K
aje_l:
    ADDI r1, -1
    ST r1, r0, AJ_EX
    CALL aje_donde              ; (el que ya se midio dos veces y dio lo mismo, no)
    LD r1, r7, 0
    LD r2, r0, AJ_SX
    SUB r1, r2
    LD r2, r7, 1
    LD r3, r0, AJ_SY
    SUB r2, r3
    OR r1, r2
    JZ r1, aje_n
    CALL aj_carga
    CALL aj_tes
    CALL aj_formas
    JZ r1, aje_si
    CALL aj_dos
    JZ r1, aje_si
aje_n:
    LD r1, r0, AJ_EX
    JNZ r1, aje_l
    LD r1, r0, AJ_T1            ; (y con un T mas)
    LD r2, r0, AJ_MT
    SUB r2, r1
    ADDI r1, 1
    JNZ r2, aje_t
    JMP sal_1
aje_donde:                      ; -> r7 = donde esta el ejemplo AJ_EX ; r8 = donde esta su salida
    LD r7, r0, AJ_EX
    LD r8, r0, TK_NIN
    MOV r1, r8
    ADDI r1, 1
    MUL r7, r1
    ADDI r7, MGEN+4
    ADD r8, r7
    RET
aje_si:                         ; dice cual, y pide que lo mida de nuevo
    CALL aje_donde
    LD r1, r7, 0
    CALL putn
    LD r1, r0, TK_NIN
    SEQI r1, 1
    JNZ r1, aje_1
    CALL putsp
    LD r1, r7, 1
    CALL putn
aje_1:
    LI r1, str_aj5
    CALL puts
    LD r1, r8, 0
    CALL putn
    LI r1, str_aj6
    CALL puts
    LD r1, r0, AJ_EX
    LD r1, r1, AJ_C
    CALL putn
    LI r1, str_aj7
    CALL puts
    CALL tk_linea
rb_s10:
    ADDI r1, 1
    JZ r1, sal_1
    CALL tk_numeros
    CALL aje_donde
    LD r1, r0, TK_CNT
    SEQI r1, 1
    JZ r1, aje_2                ; (Enter: esta bien asi)
    LD r1, r0, TKN
    LD r3, r0, AJ_EX
    LD r2, r3, AJ_C
    ST r1, r8, 0
    CALL aj_dif
    JZ r1, ajk_s                ; ahora da lo que da la cuenta: la otra vez estaba mal medido
aje_2:                          ; no: es asi ; hacen falta mas ejemplos
    LD r1, r7, 0
    ST r1, r0, AJ_SX
    LD r1, r7, 1
    ST r1, r0, AJ_SY
    JMP sal_1

aj_tp:                          ; tk71: (aju_t ; r1 = el tope) y = min(max(recta, 0), tope): un motor que tarda en arrancar, y llega hasta ahi
    ST r1, r0, CL_HI
    ST r0, r0, CL_LO
    LI r1, MGEN
    LI r2, CZ_MG
    LI r3, 96
    CALL copiar
    CALL td_limpiar
    LI r1, SI_B
    CALL si_cb
    CALL fr_code
    JNZ r1, sal_0
    LI r1, CH+7
    LI r2, 0
    CALL si_cie
    JNZ r1, sal_0
    LI r1, 3
    ST r1, r0, CL_V
    CALL aj_tq
    JNZ r1, sal_0
    LI r1, 7
    ST r1, r0, DR_SHOW
    LI r1, FR_B
    LI r3, 7
    LI r5, 12
    JMP aju_f
aj_tq:                          ; (el corte doble de tk48, despues de la recta)
    PUSH lr
    JMP ttd_pone

aj_dice:                        ; (aj_mas ; lr en la pila) usando una que se midio con error: cuanto puede errar lo que da
    LI r1, str_aj4
    CALL puts
    LD r1, r0, AJ_P
    LD r2, r0, AJ_T
    MUL r1, r2
    LD r3, r0, CH+7
    MUL r1, r3
    SHRI r1, 7
    ADD r1, r2
    CALL putn
    LI r1, 41
    CALL putc
    POP lr
    JMP putnl

str_aj1:    .str "Ninguna da justo.  Si tus numeros pueden errar un poco (hasta "
str_aj2:    .str "), hay una que pasa cerca.  La uso? (s = si ; Enter = no, son justos): "
str_aj4:    .str " (mas o menos "
str_aj5:    .str " -> "
str_aj6:    .str " no va con los demas (me da "
str_aj7:    .str ").  Medilo de nuevo: "
.tope 0xC800



.org 0x6100
; =====================================================================
;  tk65: CON POCOS EJEMPLOS, LO DEMAS LO PREGUNTA EL.  Si la persona escribe menos de 9, la sesion sigue como una charla:
;  - sin regla, pide la salida de una entrada, "Cuanto da con 37?", y busca de nuevo ; hasta 14 ejemplos.  Despues, como siempre (queda pendiente y practica) ;
;  - con una regla, la prueba la elige el: "con 37 me da 720. Esta bien?".  Si acerto, es un ejemplo mas y sigue la MISMA regla ; si no, se busca de nuevo.
;    Alcanza con 7 ejemplos o mas en total y aciertos seguidos que juntos dicen 16 bits (cada uno, lo que dice una salida, hasta 5,5 ; si esa salida ya se vio en
;    n de los K ejemplos, log2(K/n)), o con 6 seguidos, o con 3 si es una cadena sencilla de la voraz.  Antes de terminar, una segunda opinion (pq_segunda).
;  Que entrada, con una regla: 1. donde no coincide con una rival ; 2. un borde de la regla (donde la salida deja de cambiar siempre lo mismo), los dos lados ;
;  3. mas alla de lo que se vio: la mitad de lo menor, y terminadas en 59 y en 00 ; 4. una como las de los ejemplos.  Sin regla, siempre estas ultimas: el medio
;  del hueco mas grande, el punto medio entre dos, o una mezcla.
;  Una regla que ya conocia (de memoria): solo la 3 (y 7 ejemplos).  "n" es no se (o esa entrada no existe): a la segunda seguida no pregunta mas.
; =====================================================================
.equ PQ_ON,    0x5F00           ; 1 = pregunta el
.equ PQ_OK,    0x5F01           ; lo que dicen los aciertos seguidos de la regla de ahora (en cuartos de bit) ...
.equ PQ_C,     0x5F02           ; ... y cuantos son
.equ PQ_NS,    0x5F03           ; "no se" seguidos
.equ PQ_AU,    0x5F04           ; 1 = la prueba en curso la eligio el
.equ PQ_YA,    0x5F05           ; 1 = ya explico por que pregunta
.equ PQ_AT,    0x5F06           ; que ya busco: 1, 2 = mas alla de lo que se vio (pq_lejos), 4 = un borde de la regla de ahora ; 8 = contesto que no sabe ; 16 = al reves (pq_reves)
.equ PQ_HB,    0x5F07           ; 1 = hay otra elegida, para despues ...
.equ PQ_Q,     0x5F08           ; la entrada elegida (3)
.equ PQ_X,     0x5F0C           ; la entrada que se prueba (3)
.equ PQ_J,     0x5F10           ; (pq_borde) que entrada se mueve ...
.equ PQ_T,     0x5F11           ; ... cuanto ...
.equ PQ_R,     0x5F12           ; ... 1 = ya se sabe cuanto cambia siempre ...
.equ PQ_DR,    0x5F13           ; ... cuanto ...
.equ PQ_V,     0x5F14           ; ... y la salida anterior
.equ PQ_I,     0x5F15
.equ PQ_2A,    0x5F16           ; 1 = la regla de ahora ya paso la segunda opinion
.equ PQ_MU,    0x5F17           ; 1 = puts no escribe, y ct_duda no pregunta
.equ PQ_B,     0x5F18           ; ... cual (3)
.equ PQ_S,     0x5AB0           ; (segunda opinion) lo que da la regla en las entradas de sondeo (28) ; tk68: y despues, lo que da la otra (28)

pq_ini:                         ; (ya estan los ejemplos escritos)
    LD r2, r0, MI_US            ; tk70: (corrigiendo una que ya sabia, como era)
    JNZ r2, pqi_0
    LD r1, r0, RT_ON            ; tk71: (el robot con dos motores ya sabe que son medidas)
    ST r1, r0, AJ_T
    ST r0, r0, AJ_NO
pqi_0:
    LI r2, 8
pqi_l:
    ADDI r2, -1
    ST r0, r2, PQ_ON
    JNZ r2, pqi_l
    ST r0, r0, PQ_2A
    LD r1, r0, TK_K
    SLTI r1, 9
    ST r1, r0, PQ_ON
    RET

pq_aviso:                       ; (va a pedir un ejemplo) ya hay 5?
    LD r1, r0, TK_K
    SEQI r1, 5
    JZ r1, pqv_x
    LI r1, str_pq7
    JMP puts
pq_puts:                        ; r1 = texto: no se escribe si pregunta el
    LD r2, r0, PQ_ON
    JZ r2, puts
pqv_x:
    RET

pq_elige:                       ; una entrada para preguntar -> r1 = 0 si hay ; queda en PQ_Q
    PUSH lr
    CALL cr_ini
    LD r1, r0, PQ_AU
    SEQI r1, 0                  ; (sin regla, o tras un "no se", una como las de los ejemplos)
    LD r2, r0, PQ_NS
    OR r1, r2
    JNZ r1, pqe_g
    LD r1, r0, TK_HINT          ; 1. si la regla tiene una rival, donde no coinciden (una vez)
    JZ r1, pqe_b
    CALL pq_rival
    CALL pq_esta
    JNZ r1, pqe_v
pqe_b:
    LD r1, r0, PQ_HB            ; 2. un borde de la regla, y justo antes de ese borde
    JZ r1, pqe_c
    ST r0, r0, PQ_HB
    LI r1, PQ_B
    LI r2, PQ_Q
    CALL pq_tres
    JMP pqe_v
pqe_c:
    CALL pq_comun
    LD r1, r0, PQ_AT
    MOV r2, r1
    ANDI r2, 4
    JNZ r2, pqe_d
    ORI r1, 4
    ST r1, r0, PQ_AT
    CALL pq_borde
    JZ r1, pqe_v
pqe_d:
    LI r13, 1                   ; 3. mas alla de lo que se vio (hasta dos)
    CALL pq_lejos
    JZ r1, pqe_v
    LI r13, 2
    CALL pq_lejos
    JZ r1, pqe_v
    CALL pq_reves               ; tk66: esa se pregunta aunque ahi de un disparate ("a - b", con a menor que b)
    JZ r1, sal_0
    LD r1, r0, TK_K             ; ya alcanza?
    SLTI r1, 7
    LD r2, r0, PQ_OK
    SLTI r2, 64
    OR r1, r2
    JZ r1, sal_1
pqe_g:                          ; 4. si no, otra como las de los ejemplos
    CALL pq_comun
    POP lr
    RET
pqe_v:                          ; (si ahi da un disparate, esa entrada no existe: la que sigue)
    CALL pq_sale
    JNZ r1, sal_0
    JMP pqe_b

pq_sale:                        ; -> r1 = 1 si la regla da algo razonable en PQ_Q (r3 = cuanto)
    PUSH lr
    CALL pq_deq
    CALL pq_corre
    MOV r3, r1
    LI r2, 60000
    SLT r1, r2
    POP lr
    RET

pq_comun:                       ; el punto medio entre dos ejemplos: todo dentro de lo que se vio, y todo nuevo -> r1 = 0 si hay ; queda en PQ_Q
    PUSH lr
    ST r0, r0, PQ_I
pqe_l:
    LD r4, r0, TK_K
    ANDI r4, 3
    LD r1, r0, PQ_NS
    ADD r4, r1
    LD r1, r0, PQ_I
    ADD r4, r1
    LD r1, r0, MI_US            ; tk66
    JNZ r1, mi_cerca
    LD r1, r0, TK_K             ; (una vez si y otra no, una mezcla: a de un ejemplo y b de otro ; con regla, esa despues)
    LD r2, r0, PQ_AU
    OR r1, r2
    LD r2, r0, PQ_I
    ADD r1, r2
    ANDI r1, 1
    JNZ r1, pqe_m
    LD r3, r0, CR_NV
    JZ r3, pqe_m
    MOD r4, r3
    LI r1, PQ_Q
    CALL pq_sonda
    JMP pqe_p
pqe_m:
    CALL pq_medio
    LD r1, r0, PQ_AT            ; (si contesto que no sabe, quiza esas entradas no existen: a menos b, con a mayor que b)
    ANDI r1, 8
    LD r2, r0, PQ_I
    OR r1, r2
    SLTI r1, 2
    JZ r1, pqe_p
    CALL pq_huecos
pqe_p:
    CALL pq_esta
    JZ r1, pqe_n
    LD r1, r0, PQ_AU
    JZ r1, sal_0
    CALL pq_sale
    JZ r1, pqe_n
    LD r1, r0, PQ_I
    SLTI r1, 20
    JZ r1, sal_0
    MOV r1, r3
    CALL pq_vista               ; ... con una salida que no este en los ejemplos (si no hay, cualquiera)
    JZ r1, sal_0
pqe_n:
    LD r1, r0, PQ_I
    ADDI r1, 1
    ST r1, r0, PQ_I
    SLTI r1, 40
    JNZ r1, pqe_l
    LD r5, r0, PQ_C             ; (entre los ejemplos no queda ninguna: 1, 2, 3 y 4.  La que sigue ; si ya acerto, una vez y media la mayor, mientras la salida entre)
pqe_u:
    LI r2, 3
pqe_u1:
    ADDI r2, -1
    LD r1, r2, CR_MX
    MOV r3, r1
    SHRI r3, 1
    JZ r5, pqe_u2
    ADD r1, r3
pqe_u2:
    ADDI r1, 1
    ST r1, r2, PQ_Q
    JNZ r2, pqe_u1
    JZ r5, sal_0
    CALL pq_sale
    JNZ r1, sal_0
    LI r5, 0
    JMP pqe_u

pq_vista:                       ; r1 = una salida -> r1 = cuantos ejemplos la tienen
    LD r8, r0, CR_K
    LI r3, 0
pqw_l:
    ADDI r8, -1
    LD r2, r8, CR_Y
    SUB r2, r1
    SEQI r2, 0
    ADD r3, r2
    JNZ r8, pqw_l
    MOV r1, r3
    RET

pq_resto:                       ; r5 = entrada -> r6, r7 = las mayores y las menores dos ultimas cifras de los ejemplos ; r9 = la menor ; r1 = 0 si llega a 100 o mas
    MOV r3, r5
    MULI r3, 48
    LD r8, r0, CR_K
    LI r6, 0
    LI r7, 99
    LI r9, 65535
pqt_l:
    LD r1, r3, CR_V
    MOV r2, r1
    SLT r2, r9
    JZ r2, pqt_0
    MOV r9, r1
pqt_0:
    MODI r1, 100
    MOV r2, r6
    SLT r2, r1
    JZ r2, pqt_1
    MOV r6, r1
pqt_1:
    MOV r2, r1
    SLT r2, r7
    JZ r2, pqt_2
    MOV r7, r1
pqt_2:
    ADDI r3, 1
    ADDI r8, -1
    JNZ r8, pqt_l
    LD r1, r5, CR_MX
    SLTI r1, 100
    RET

pq_lejos:                       ; mas alla de lo que se vio (r13 = 1 y 2, una vez cada una) -> r1 = 0 si hay ; cambia PQ_Q
    PUSH lr                     ;    entradas de 3 cifras o mas: una terminada en 59 y la siguiente en 00 (r13 = 2: al reves): horas y minutos se pasan de los 60 ahi
    LD r2, r0, PQ_AT            ;    r13 = 1: ademas, la mitad de lo menor que se vio
    MOV r1, r13
    ORI r1, 8
    AND r1, r2
    JNZ r1, sal_1
    OR r2, r13
    ST r2, r0, PQ_AT
    MOV r12, r13
    LI r11, 0                   ; r11 = 1: algo cae afuera
    LI r5, 0
pqj_l:
    CALL pq_resto
    MOV r3, r13
    SEQI r3, 1                  ; r3 = 1: con la mitad
    MOV r2, r9
    SLTI r2, 100
    AND r2, r3
    OR r1, r2
    JNZ r1, pqj_b
    LD r4, r5, PQ_Q
    DIVI r4, 100
    JZ r3, pqj_1
    MOV r4, r9
    DIVI r4, 100
    MOV r2, r4
    ADDI r4, 1
    SHRI r4, 1
    SUB r2, r4                  ; (tk66: la mitad cae afuera)
    OR r11, r2
pqj_1:
    MULI r4, 100
    MOV r1, r12
    ANDI r1, 1
    ADDI r12, 1
    JZ r1, pqj_0
    ADDI r4, 59
    SLTI r6, 58
    OR r11, r6
    JMP pqj_s
pqj_0:
    SLTI r7, 3
    XORI r7, 1
    OR r11, r7
    JMP pqj_s
pqj_b:                          ; (de menos de 100)
    MOV r4, r9
    SLTI r9, 4
    XORI r9, 1
    AND r3, r9
    JZ r3, pqj_n
    LI r11, 1
    ADDI r4, 1
    SHRI r4, 1
pqj_s:
    ST r4, r5, PQ_Q
pqj_n:
    ADDI r5, 1
    LD r1, r0, TK_NIN
    SUB r1, r5
    JNZ r1, pqj_l
    JZ r11, sal_1
    CALL pq_esta
    JZ r1, sal_1
    JMP sal_0

pq_borde:                       ; desde la entrada elegida, de a uno: donde deja de cambiar siempre lo mismo la salida? -> r1 = 0, y en PQ_Q esa entrada ; la de justo antes, en PQ_B
    PUSH lr
    ST r0, r0, PQ_J
pqo_j:
    CALL pq_deq
    LD r5, r0, PQ_J             ; (a mitad de camino entre la menor y esa)
    CALL pq_resto
    LD r1, r5, PQ_X
    ADD r1, r9
    SHRI r1, 1
    ST r1, r5, PQ_X
    ST r0, r0, PQ_T
    ST r0, r0, PQ_R
    CALL pq_corre
    ST r1, r0, PQ_V
pqo_t:
    LD r5, r0, PQ_J
    LD r1, r5, PQ_X
    ADDI r1, 1
    ST r1, r5, PQ_X
    LD r2, r5, CR_MX
    SLT r2, r1
    JNZ r2, pqo_n
    LD r1, r0, PQ_T
    ADDI r1, 1
    ST r1, r0, PQ_T
    SLTI r1, 200
    JZ r1, pqo_n
    CALL pq_corre
    LD r2, r0, PQ_V
    ST r1, r0, PQ_V
    SUB r1, r2                  ; r1 = lo que cambio
    LD r2, r0, PQ_R
    JNZ r2, pqo_r
    LD r2, r0, PQ_DR            ; dos veces seguidas lo mismo: eso es lo de siempre
    ST r1, r0, PQ_DR
    SUB r2, r1
    LD r1, r0, PQ_T
    SLTI r1, 2
    OR r1, r2
    SEQI r1, 0
    ST r1, r0, PQ_R
    JMP pqo_t
pqo_r:
    LD r2, r0, PQ_DR
    SUB r1, r2
    JZ r1, pqo_t
    LD r5, r0, PQ_J             ; un borde
    CALL pq_resto
    LD r4, r5, PQ_X
    JNZ r1, pqo_v               ; (menos de 100: vale)
    MOV r1, r4                  ; con 3 cifras o mas, las dos ultimas, de los dos lados, no mayores que las que se vieron (si no, quiza no existe)
    MODI r1, 100
    MOV r2, r6
    SLT r2, r1
    JNZ r2, pqo_t
    ADDI r1, 99
    MODI r1, 100
    SLT r6, r1
    JNZ r6, pqo_t
pqo_v:
    LD r6, r5, PQ_Q
    ST r4, r5, PQ_Q
    CALL pq_esta
    LD r5, r0, PQ_J
    JNZ r1, pqo_s
    ST r6, r5, PQ_Q             ; (ese ya es un ejemplo)
    JMP pqo_t
pqo_s:
    ADDI r4, -1                 ; el de antes queda para la otra pregunta
    ST r4, r5, PQ_X
    LI r1, PQ_X
    LI r2, PQ_B
    CALL pq_tres
    LI r5, PQ_B
    CALL pq_est5                ; (si no es uno de los ejemplos)
    ST r1, r0, PQ_HB
    JMP sal_0
pqo_n:
    LD r1, r0, PQ_J
    ADDI r1, 1
    ST r1, r0, PQ_J
    LD r2, r0, TK_NIN
    SUB r1, r2
    JNZ r1, pqo_j
    JMP sal_1

pq_esta:                        ; PQ_Q es uno de los ejemplos? -> r1 = 0 si
    LI r5, PQ_Q
pq_est5:                        ; (la que esta en r5)
    LD r8, r0, CR_K
pqa_l:
    ADDI r8, -1
    LD r1, r8, CR_V
    LD r2, r5, 0
    SUB r1, r2
    LD r3, r0, TK_NIN
    SLTI r3, 2
    JNZ r3, pqa_1
    LD r2, r8, CR_V+48
    LD r7, r5, 1
    SUB r2, r7
    OR r1, r2
    LD r3, r0, TK_NIN
    SLTI r3, 3
    JNZ r3, pqa_1
    LD r2, r8, CR_V+96
    LD r7, r5, 2
    SUB r2, r7
    OR r1, r2
pqa_1:
    JZ r1, pqa_f
    JNZ r8, pqa_l
pqa_f:
    RET

pq_deq:                         ; PQ_X = PQ_Q
    LI r1, PQ_Q
    LI r2, PQ_X
pq_tres:
    LI r3, 3
    JMP copiar

pq_corre:                       ; la regla, con la entrada PQ_X -> r1 = lo que da
    PUSH lr
    LI r2, 8
pqx_z:
    ADDI r2, -1
    ST r0, r2, CH
    JNZ r2, pqx_z
    LD r3, r0, TK_NIN
pqx_l:
    ADDI r3, -1
    LD r1, r3, PQ_X
    ST r1, r3, CH
    JNZ r3, pqx_l
    CALL correr_cadena
    LD r1, r0, CH+7
    POP lr
    RET

pq_cual:                        ; escribe la entrada elegida
    PUSH lr
    LD r1, r0, PQ_Q
    CALL putn
    LD r1, r0, TK_NIN
    SLTI r1, 2
    JNZ r1, sal_x
    CALL putsp
    LD r1, r0, PQ_Q+1
    CALL putn
    LD r1, r0, TK_NIN
    SLTI r1, 3
    JNZ r1, sal_x
    CALL putsp
    LD r1, r0, PQ_Q+2
    CALL putn
    POP lr
    RET

pq_regla:                       ; (hay regla) hace falta probarla mas? -> r1 = 0, y la entrada en TKN ; 1 = que pruebe la persona, si quiere
    PUSH lr
    ST r0, r0, PQ_AU
    LD r1, r0, PQ_ON
    JZ r1, sal_1
    LD r1, r0, TK_MET
    SEQI r1, 10
    JZ r1, pqr_0
    CALL cr_ini                 ; (una que ya conocia) si los ejemplos dicen 21 bits, alcanza con mirar mas alla de lo que se vio (y 7 ejemplos)
    CALL pq_dice4
    LD r2, r0, TK_K
    MUL r1, r2
    SLTI r1, 84
    JNZ r1, pqr_0
    LI r1, 64
    ST r1, r0, PQ_OK
    ST r1, r0, PQ_2A
    LD r1, r0, PQ_AT
    ORI r1, 4
    ST r1, r0, PQ_AT
pqr_0:
    LD r1, r0, CZ_ON            ; (la cruz no es una cadena: esa la prueba la persona)
    JNZ r1, pqr_f
    LD r1, r0, PQ_NS
    SLTI r1, 2
    JZ r1, pqr_f
    LD r1, r0, TK_K
    SLTI r1, 18
    JZ r1, pqr_f
    LI r1, 1
    ST r1, r0, PQ_AU
    CALL pq_elige
    JZ r1, pqr_q
    LD r1, r0, PQ_OK
    SLTI r1, 64
    JNZ r1, pqr_f
    CALL pq_segunda
    JNZ r1, pqr_f
pqr_q:
    LI r1, PQ_Q
    LI r2, TKN
    CALL pq_tres
    JMP sal_0
pqr_f:                          ; no pregunta mas: los ejemplos nuevos cuentan como los demas (2 reservados: la regla se puede guardar)
    ST r0, r0, PQ_ON
    ST r0, r0, PQ_AU
    CALL tk_reservar
    LD r2, r0, TK_NT
    ST r2, r0, MGEN+3
    LD r1, r0, TK_K
    SUB r1, r2
    ST r1, r0, MGEN+2
    LD r1, r0, PQ_OK
    SLTI r1, 64
    JZ r1, pqr_c
    LI r1, str_pq8
    CALL puts
    JMP sal_1
pqr_c:
    LI r1, 1
    ST r1, r0, TK_CONF          ; (la persona ya dijo que esta bien, y en entradas que la regla no conocia)
    LI r1, str_pq3
    CALL puts
    JMP sal_1

pq_segunda:                     ; (la regla ya acerto lo que hace falta) con los ejemplos que hay ahora, saldria otra? si da distinto en una de las de sondeo, falta esa pregunta
    PUSH lr                     ;    -> r1 = 0 ; la regla de ahora queda siempre (si no es, la persona lo va a decir)
    LD r1, r0, PQ_2A
    JNZ r1, sal_1
    LI r1, 1
    ST r1, r0, PQ_2A
    CALL tk_reservar            ; (el orden de los ejemplos, y con el las entradas de sondeo, ya no cambian)
    CALL cr_ini
    LI r1, PQ_S
    CALL pq_todas
    LI r1, CA_REG               ; (la copia de las correcciones: ahora no la usa nadie, ct_duda no corre)
    LI r2, CA_RB
    CALL mt_guardar
    LI r1, 1
    ST r1, r0, PQ_MU            ; (callado)
    ST r0, r0, RE_ON
    CALL tk_buscar
    PUSH r1
    JNZ r1, pqg_1
    CALL cr_ini
    LI r1, PQ_S+28
    CALL pq_todas
    ST r0, r0, SG_NH
    CALL pq_opina               ; (y el buscador de columnas, aunque la regla sea de otro metodo)
pqg_1:
    ST r0, r0, PQ_MU
    LD r1, r0, TK_HINT          ; (la nueva tiene una rival?)
    ST r1, r0, PQ_J
    CALL pq_rival
    LI r1, CA_REG
    LI r2, CA_RB
    CALL mt_volver
    CALL cr_ini
    POP r1
    JNZ r1, sal_1
    LD r3, r0, CR_NV
pqg_l:
    JZ r3, pqg_r
    ADDI r3, -1
    LD r1, r3, PQ_S
    LD r2, r3, PQ_S+28
    SUB r1, r2
    JZ r1, pqg_l
    MOV r4, r3
    LI r1, PQ_Q
    CALL pq_sonda
    JMP sal_0
pqg_r:                          ; (es la misma: donde no coincide con esa rival)
    LD r1, r0, PQ_J
    JZ r1, sal_1
    CALL pq_esta
    SEQI r1, 0
    POP lr
    RET

pq_opina:
    PUSH lr
    JMP ct_opina

pq_todas:                       ; r1 = donde: lo que da la regla en cada entrada de sondeo
    PUSH lr
    ST r1, r0, PQ_J
    ST r0, r0, PQ_I
pqh_l:
    LD r4, r0, PQ_I
    LD r1, r0, CR_NV
    SUB r1, r4
    JZ r1, sal_x
    LI r1, PQ_X
    CALL pq_sonda
    CALL pq_corre
    LD r4, r0, PQ_I
    LD r2, r0, PQ_J
    ADD r2, r4
    ST r1, r2, 0
    ADDI r4, 1
    ST r4, r0, PQ_I
    JMP pqh_l

pq_sonda:                       ; r4 = cual de las de sondeo, r1 = adonde se copia
    LD r2, r4, CR_V+20
    ST r2, r1, 0
    LD r2, r4, CR_V+68
    ST r2, r1, 1
    LD r2, r4, CR_V+116
    ST r2, r1, 2
    RET

pq_abre:                        ; tk66: (la cadena ya corrio) la prueba la eligio el, y ahi la resta bajo de cero? -> r1 != 0: la pregunta es abierta
    LD r1, r0, PQ_AU
    JZ r1, pqa_x
    LD r1, r0, CH+7             ; (de 2^24 para arriba: un numero grande que si puede ser, como 9! = 362880, se pregunta como siempre)
    SHRI r1, 24
pqa_x:
    RET

pq_cuanto:                      ; "Cuanto da con ...? "
    PUSH lr
    LI r1, str_pqc
    CALL puts
    CALL pq_cual
    LI r1, str_pq6
    CALL puts
    JMP sal_0

pq_dice:                        ; (la cadena ya corrio) si la prueba la eligio el, la pregunta -> r1 = 0
    PUSH lr
    LD r1, r0, PQ_AU
    JZ r1, sal_1
    CALL pq_abre
    JNZ r1, pqd_a
    LD r1, r0, PQ_YA
    JNZ r1, pqd_1
    LI r1, str_pq0
    CALL puts
pqd_1:
    LI r1, 1
    ST r1, r0, PQ_YA
    LI r1, str_pq1
    CALL puts
    CALL pq_cual
    LI r1, str_pq2
    CALL puts
    LD r1, r0, CH+7
    CALL putn
    LI r1, str_pq4
    CALL puts
    JMP sal_0
pqd_a:
    CALL pq_cuanto
    JMP sal_0

pq_bien:                        ; (dijo que esta bien) si la prueba la eligio el: un acierto mas, y un ejemplo mas ; la regla sigue -> r1 = 0
    PUSH lr
    LD r1, r0, PQ_AU
    JZ r1, sal_1
    LD r1, r0, CH+7
    ST r1, r0, TKN
    CALL pq_vista
    JZ r1, pqb_n
    CALL cr_lg4                 ; (una salida que ya se vio en n de los K ejemplos dice log2(K/n))
    PUSH r1
    LD r1, r0, CR_K
    CALL cr_lg4
    POP r2
    SUB r1, r2
    JMP pqb_1
pqb_n:
    CALL pq_dice4
pqb_1:
    LD r2, r0, PQ_OK
    ADD r2, r1
    ST r2, r0, PQ_OK
    LD r1, r0, PQ_C
    ADDI r1, 1
    ST r1, r0, PQ_C
    MOV r4, r1
    SLTI r4, 3
    XORI r4, 1
    SLTI r1, 6                  ; (con 6 aciertos seguidos tambien alcanza: si las salidas son 0 y 1, cada uno dice poco ...
    JZ r1, pqb_2
    LD r1, r0, TK_MET           ;  ... y con 3, si es una cadena sencilla: contando los escritos, 10 bits mas de lo que cuesta, a 8 por modulo)
    CALL cf_umbral              ; tk67
    AND r4, r1
    CALL pq_dice4
    LD r2, r0, TK_K
    MUL r1, r2
    SLT r1, r6
    XORI r1, 1
    AND r1, r4
    JZ r1, pqb_3
pqb_2:
    LI r1, 64
    ST r1, r0, PQ_OK
pqb_3:
    ST r0, r0, PQ_NS
    CALL tk_agrega
    JMP sal_0

pq_dice4:                       ; -> r1 = lo que dice una salida nueva, en cuartos de bit (hasta 5,5 bits: hacen falta 3 o mas)
    LD r1, r0, CR_LGD
    MOV r2, r1
    SLTI r2, 22
    JNZ r2, pqb_x
    LI r1, 22
pqb_x:
    RET

pq_mal:                         ; (la persona dio otra salida) la regla no era: nada acerto todavia
    LD r1, r0, PQ_AT
    ANDI r1, 8                  ; (la que venga tiene sus bordes, y lo que se vio llega mas lejos)
    ST r1, r0, PQ_AT
    ST r0, r0, PQ_2A
    ST r0, r0, PQ_HB
    ST r0, r0, PQ_OK
    ST r0, r0, PQ_C
    ST r0, r0, PQ_NS
    ST r0, r0, PQ_YA
    ST r0, r0, PQ_AU
    RET

pq_nose:                        ; (no contesto un numero) -> r1 = 0 si la prueba la habia elegido el: que elija otra
    LD r1, r0, PQ_AU
    SEQI r1, 0
    JNZ r1, pqv_x
pq_nos1:
    LD r2, r0, PQ_NS
    ADDI r2, 1
    ST r2, r0, PQ_NS
    LD r2, r0, PQ_AT            ; (quiza esa entrada no existe: mas alla de lo que se vio no pregunta mas)
    ORI r2, 8
    ST r2, r0, PQ_AT
    RET

pq_busca:                       ; (con un ejemplo mas) -> r1 = 0 si hay regla
    PUSH lr
    LD r1, r0, PQ_ON
    JZ r1, pqs_1
    ST r0, r0, RE_ON            ; (con cada ejemplo, todo de nuevo: puede salir algo mas sencillo)
    ST r0, r0, CLOCK            ; (y con todo el tiempo)
    CALL tk_reservar
pqs_1:
    CALL aj_buscar               ; tk70
    POP lr
    RET

pq_nada:                        ; (ninguna regla cumple) si pregunta el, y hay menos de 14 ejemplos: pide otro y busca de nuevo -> r1 = 0 si salio
    PUSH lr
    ST r0, r0, PQ_AU
    CALL pq_mal
pqn_l:
    LD r1, r0, PQ_ON
    JZ r1, sal_1
    LD r1, r0, TK_K
    LD r2, r0, MI_US            ; (tk66: corrigiendo una que ya sabia, hasta 19)
    MULI r2, 5
    ADDI r2, 14
    SLT r1, r2
    JZ r1, sal_1
    LD r1, r0, PQ_NS
    SLTI r1, 2
    JZ r1, sal_1
    CALL pq_elige
    JNZ r1, sal_x
    LI r1, str_pq5
    CALL puts
    CALL pq_cuanto
    CALL tk_linea
rb_s3:
    ADDI r1, 1
    JZ r1, sal_1                ; (se cerro la entrada)
    CALL tk_numeros
    LD r1, r0, TK_CNT
    SEQI r1, 1
    JNZ r1, pqn_1
    CALL pq_nos1
    JMP pqn_l
pqn_1:
    ST r0, r0, PQ_NS
    LI r1, PQ_Q
    LI r2, TKS
    CALL pq_tres
    CALL tk_agrega
    CALL pq_busca
    JNZ r1, pqn_l
    POP lr
    RET

aj_lleno:                       ; tk70: (tk_cx2) ya hay 20 ejemplos: usando una que ya sabia, se olvida de uno viejo
    LD r1, r0, MI_US
    JZ r1, ajn_1
    LD r3, r0, TK_NIN
    ADDI r3, 1
    LI r2, MGEN+4
    MOV r1, r2
    ADD r1, r3
    LI r3, 80
    CALL copiar
    LI r1, TK_MAXEJ-1
    ST r1, r0, TK_K
    JMP tk_ca
ajn_1:
    LI r1, str_tkf
    CALL puts
    JMP tk_pr

str_pq0:    .str "Con pocos ejemplos puede ser casualidad: "
str_pq1:    .str "con "
str_pq2:    .str " me da "
str_pq3:    .str "(acerto entradas nuevas: creo que es esta)\n"
str_pq8:    .str "(todavia no estoy seguro)\n"
str_pq4:    .str ". Esta bien? (Enter = si; si no, la salida correcta; n = no se): "
str_pq5:    .str "Con estos no me alcanza. "
str_pqc:    .str "Cuanto da con "
str_pq6:    .str "? (n o Enter = no se): "
str_pq7:    .str "(ya puedo empezar: Enter vacio, y lo demas lo pregunto yo)\n"

.tope 0x6400                    ; (tk66) desde ahi es memoria de trabajo: TKLD, P2

.org 0x6800
; =====================================================================
;  tk62: METODOS PROPIOS.  Cuando nada sirve, el sistema arma otra manera de mirar los datos: columnas nuevas hechas con las
;     entradas, y sobre ellas los metodos baratos de siempre.  Un metodo propio es una lista de 1 a 4 PASOS:
;        clase 0  partir la columna i en k:  quedan  i div k  y, al lado,  i mod k
;        clase 1  poner al lado  i mod k     clase 2  cambiar i por  i mod k     clase 3  cambiar i por  i div k
;        clase 4  juntar i con la columna que sigue (suma, producto o resta), en su lugar     clase 5  lo mismo, al lado
;     paso = numero k (1 = la columna que sigue) o codigo de operacion | i << 7 | clase << 9
;  Cada paso es uno o dos modulos de los de siempre (LD, LI|LD, op, ST, RET), que pasan por verificar.  La regla entera es
;  los pasos y despues los modulos del metodo barato, que leen las columnas nuevas (c1..c5) en vez de las entradas.
;  Antes de aceptarlo lo pone a prueba (mp_loo): esconde los ejemplos de a uno, busca con los demas y tiene que adivinar el escondido.
;  Si la persona confirma la regla, lo que se guarda es el METODO (los pasos), no la regla: PERS+256, del ultimo que sirvio al que
;  hace mas que no sirve.  Los propios se prueban antes que lo mas caro, en cualquiera de las entradas, y sirven para armar otros.
; =====================================================================
.equ MP_S,    0xFE00            ; slots que ocupan los pasos de la regla instalada (0 = no usa un metodo propio)
.equ MP_C,    0xFE01            ; canal de cada columna (4) ; sin metodo propio, 0 1 2 3
.equ MP_X,    0xFE05            ; primer canal libre ; sin metodo propio, 3
.equ MP_VIA,  0xFE06            ; 0 = armado en esta sesion ; n = es el metodo propio n
.equ MP_T,    0xFE07            ; los pasos (4 ; 0 = no hay mas ; con lugar para 9 mientras se arma)
.equ MP_TAM,  11                ; (lo que se guarda en una correccion)
.equ MP_N0,   0xFE14            ; entradas del problema
.equ MP_NC,   0xFE15            ; columnas
.equ MP_ON,   0xFE16            ; 1 mientras se busca sobre columnas nuevas
.equ MP_I,    0xFE17
.equ MP_W,    0xFE18
.equ MP_J,    0xFE19
.equ MP_F,    0xFE1A
.equ MP_PS,   0xFE1B            ; PER_SUG y RE_NH, como estaban
.equ MP_NH,   0xFE1C
.equ MP_PT,   0xFE1D            ; plantilla
.equ MP_P,    0xFE1E
.equ MP_FA,   0xFE1F            ; que metodos baratos (lugar en mp_sol)
.equ MP_IX,   0xFE20            ; numero de cada paso de la plantilla (4)
.equ MP_DT,   0xFE24            ; (mp_lin) inverso del determinante sin sus factores 2, y cuantos eran
.equ MP_DS,   0xFE25
.equ MP_E,    0xFE26
.equ MP_Q,    0xFE27            ; canal del resultado de un paso ; 1 = va al lado
.equ MP_AP,   0xFE28
.equ MP_H,    0xFE29            ; filas escondidas
.equ MP_G,    0xFE2A
.equ MP_M,    0xFE30            ; (mp_lin) 3 filas de 4
.equ MP_CO,   0xFE40            ; (mp_det) 9
.equ MP_FI,   0xFE50            ; (mp_filas) 17
.equ MP_DY,   0xFE61            ; cuantas salidas distintas hay en los ejemplos
.equ MP_O,    0xFE68            ; operacion con que se hizo cada canal (8 ; 0 = es una entrada)
.equ MP_TB,   0x5A60            ; los ejemplos con las columnas nuevas (hasta 20 x 4)
.equ MP_LIM,  1750000000        ; despues de estos pasos no se empieza otro
.equ MPL,     PERS+256          ; cuantos metodos propios hay (en el modo teclado esta zona no se usaba)
.equ MPL_D,   PERS+257          ; 5 palabras cada uno: los pasos y cuantas veces sirvio
.equ MPL_MAX, 12

mp_id:                          ; ninguna regla con metodo propio: cada columna es su entrada
    ST r0, r0, MP_S
    ST r0, r0, MP_C
    LI r1, 3
    ST r1, r0, MP_X
mid_l:
    ST r1, r1, MP_C
    ADDI r1, -1
    JNZ r1, mid_l
    RET

mp_prim:                        ; r5 = operacion, r2 = canal, r3 = OP_LI | OP_LD, r4 = numero | canal: un modulo mas -> r1 = 0 ; MP_Q = canal del resultado
    PUSH lr
    LI r1, PRO_W
    CALL rl_slot
    LD r4, r0, MP_X
    MOV r1, r4
    SLTI r1, 6                  ; c6 y c7 son de los metodos
    JZ r1, mpi_m
    ADDI r4, 1
    ST r4, r0, MP_X
    ADDI r4, -1
    JMP mpi_n
mpi_m:                          ; no quedan canales nuevos: uno que ya no use ninguna columna
    LD r4, r0, MP_N0
    ADDI r4, -1
mpi_b:
    ADDI r4, 1
    MOV r1, r4
    SLTI r1, 6
    JZ r1, sal_1
    LD r2, r0, MP_NC
mpi_c:
    JZ r2, mpi_n
    ADDI r2, -1
    LD r1, r2, MP_C
    SUB r1, r4
    JNZ r1, mpi_c
    JMP mpi_b
mpi_n:
    ST r4, r0, MP_Q
    LD r1, r0, PRO_W+2
    SHRI r1, 24
    ST r1, r4, MP_O             ; con que operacion se hizo lo que hay en ese canal
    LD r1, r0, PRO_W+3          ; (rl_slot escribe en c7)
    ADDI r1, -7
    ADD r1, r4
    ST r1, r0, PRO_W+3
    LI r2, 5
    ST r2, r0, PRO_N
    LI r1, PRO_W
    CALL verificar
    JNZ r1, sal_x
    LD r2, r0, MP_S
    MOV r1, r2
    SLTI r1, NSLOT
    JZ r1, sal_1
    ADDI r2, 1
    ST r2, r0, MP_S
    ADDI r2, -1
    CALL td_put5
    JMP sal_0

mp_paso:                        ; r1 = paso: su modulo (o los dos) y las columnas que quedan -> r1 = 0 si entra
    PUSH lr
    ST r1, r0, MP_W
    MOV r2, r1
    SHRI r2, 9
    JNZ r2, mps_1
    PUSH r1                     ; partir: primero se pone al lado el resto, despues se divide
    ADDI r1, 512
    CALL mp_paso
    POP r2
    JNZ r1, sal_x
    ST r2, r0, MP_W
mps_1:
    LD r4, r0, MP_W
    MOV r5, r4
    SHRI r5, 9                  ; clase
    MOV r1, r5
    ANDI r1, 3
    SEQI r1, 1
    ST r1, r0, MP_AP            ; 1 y 5: al lado
    MOV r6, r4
    SHRI r6, 7
    ANDI r6, 3                  ; columna
    ANDI r4, 127
    LD r7, r0, MP_NC
    MOV r2, r6
    SLT r2, r7
    JZ r2, sal_1
    ST r6, r0, MP_J
    LD r2, r6, MP_C
    ADDI r2, CH
    MOV r1, r5
    SLTI r1, 4
    JNZ r1, mps_u
    MOV r5, r4
    ADDI r6, 1
    JMP mps_b
mps_u:
    ADDI r6, 1                  ; (la que sigue)
    JNZ r5, mps_w
    ADDI r6, 1                  ; al partir, el resto ya esta en el medio
mps_w:
    ADDI r5, -1                 ; 1 y 2: el resto ; 0 y 3: el cociente
    SLTI r5, 2
    MOV r1, r5
    LI r5, OP_MOD
    JNZ r1, mps_v
    LI r5, OP_DIV
mps_v:
    LI r3, OP_LI
    MOV r1, r4
    SEQI r1, 1
    JZ r1, mps_p
    MOD r6, r7                  ; por la que sigue: solo si es una entrada
    LD r4, r6, MP_C
    LD r1, r0, MP_N0
    SLT r4, r1
    JZ r4, sal_1
mps_b:                          ; con la columna que sigue
    MOV r1, r7
    SLTI r1, 2
    JNZ r1, sal_x
    LI r3, OP_LD
    MOD r6, r7
    LD r4, r6, MP_C
    ADDI r4, CH
mps_p:
    LD r1, r0, MP_AP
    JNZ r1, mps_x
    LD r6, r0, MP_J             ; se reemplaza: su canal queda libre
    LI r1, 255
    ST r1, r6, MP_C
mps_x:
    CALL mp_prim
    JNZ r1, sal_x
    LD r3, r0, MP_Q
    LD r6, r0, MP_J
    LD r7, r0, MP_NC
    LD r1, r0, MP_AP
    JNZ r1, mps_a
    ST r3, r6, MP_C             ; en su lugar
    LD r5, r0, MP_W
    SHRI r5, 9
    SEQI r5, 4
    JZ r5, sal_0
    ADDI r6, 1                  ; juntar: la que sigue se va
    MOD r6, r7
    ADDI r7, -1
    ST r7, r0, MP_NC
mps_q:
    MOV r1, r6
    SLT r1, r7
    JZ r1, sal_x
    LD r1, r6, MP_C+1
    ST r1, r6, MP_C
    ADDI r6, 1
    JMP mps_q
mps_a:                          ; al lado de la columna i: las que siguen se corren un lugar
    MOV r1, r7
    SLTI r1, 4
    JZ r1, sal_1
    ADDI r7, 1
    ST r7, r0, MP_NC
mps_i:
    ADDI r7, -1
    MOV r1, r7
    SUB r1, r6
    ADDI r1, -1
    JZ r1, mps_f
    LD r1, r7, MP_C-1
    ST r1, r7, MP_C
    JMP mps_i
mps_f:
    ST r3, r7, MP_C
    JMP sal_0

mp_armar:                       ; los pasos de MP_T, hechos modulos -> r1 = 0 ; MP_C, MP_NC = las columnas
    PUSH lr
    CALL td_limpiar
    CALL mp_id
    LD r1, r0, MP_N0
    ST r1, r0, MP_NC
    ST r1, r0, MP_X
    ST r0, r0, MP_I
mpa_l:
    LD r1, r0, MP_I
    LD r1, r1, MP_T
    JZ r1, sal_x
    CALL mp_paso
    JNZ r1, sal_x
    LD r1, r0, MP_I
    ADDI r1, 1
    ST r1, r0, MP_I
    SLTI r1, 4
    JNZ r1, mpa_l
    JMP sal_x                   ; (r1 = 0)

mp_tabla:                       ; MP_TB = los ejemplos de CZ_MG con las columnas nuevas ; r1 = 0 si ninguna es constante ni igual a la de al lado
    PUSH lr
    LD r1, r0, MP_N0
    ST r1, r0, RZ_N
    LI r9, CZ_MG+4
    LI r10, MP_TB
    LD r11, r0, TK_K
mpt_l:
    MOV r1, r9
    LI r2, RZ_X
    LD r3, r0, MP_N0
    CALL copiar
    MOV r9, r1
    CALL rz_run
    LI r12, 0
mpt_c:
    LD r1, r12, MP_C
    LD r1, r1, CH
    ST r1, r10, 0
    ADDI r10, 1
    ADDI r12, 1
    LD r2, r0, MP_NC
    MOV r1, r12
    SLT r1, r2
    JNZ r1, mpt_c
    LD r1, r9, 0                ; la salida
    ST r1, r10, 0
    ADDI r9, 1
    ADDI r10, 1
    ADDI r11, -1
    JNZ r11, mpt_l
mpt_k:                          ; (r12 = columnas) la columna r12 - 1: tiene dos valores distintos, y no es igual a la de al lado?
    LI r2, MP_TB-1
    ADD r2, r12
    LD r3, r2, 0
    LD r4, r0, TK_K
    LI r6, 0
    MOV r7, r12
    SEQI r7, 1
mpt_j:
    LD r5, r2, 0
    LD r1, r2, -1
    SUB r1, r5
    OR r7, r1
    SUB r5, r3
    OR r6, r5
    LD r5, r0, MP_NC
    ADDI r5, 1
    ADD r2, r5
    ADDI r4, -1
    JNZ r4, mpt_j
    JZ r6, sal_1
    JZ r7, sal_1
    ADDI r12, -1
    JNZ r12, mpt_k
    JMP sal_0

mp_mision:                      ; MGEN = MP_TB sin las filas MP_H y MP_G
    PUSH lr
    LD r1, r0, MP_NC
    ST r1, r0, MGEN+1
    ST r0, r0, MGEN+2
    ST r0, r0, MGEN+3
    LI r10, MP_TB
    LI r11, MGEN+4
    LI r12, 0
mpm_l:
    MOV r1, r10
    MOV r2, r11
    LD r3, r0, MP_NC
    ADDI r3, 1
    CALL copiar
    MOV r10, r1
    LD r1, r0, MP_H
    SUB r1, r12
    JZ r1, mpm_n
    LD r1, r0, MP_G
    SUB r1, r12
    JZ r1, mpm_n
    MOV r11, r2
    LD r2, r0, CZ_MG+2          ; se cuenta donde estaba: entrenamiento o reservados
    MOV r1, r12
    SLT r1, r2
    XORI r1, 1
    LD r2, r1, MGEN+2
    ADDI r2, 1
    ST r2, r1, MGEN+2
mpm_n:
    ADDI r12, 1
    LD r2, r0, TK_K
    MOV r1, r12
    SLT r1, r2
    JNZ r1, mpm_l
    POP lr
    RET

mp_resolver:                    ; los metodos baratos, sobre MGEN -> r1 = 0 si uno instalo una regla
    PUSH lr
    LD r1, r0, MGEN+1
    ST r1, r0, TK_NIN
    LI r1, 2                    ; (como la busqueda interna del tope: sin sugerencias)
    ST r1, r0, CL_SUB
    LI r1, 1
    ST r1, r0, MP_ON
    LD r2, r0, MP_FA
    ST r2, r0, MP_I
mpr_l:
    LD r2, r0, MP_I
    LD r2, r2, mp_sol
    LI r1, 1
    JZ r2, mpr_x
    LI r1, 2                    ; td_si: una de las dos partes puede ser constante
    CALLR r2
    JZ r1, mpr_x
    LD r1, r0, MP_I
    ADDI r1, 1
    ST r1, r0, MP_I
    JMP mpr_l
mpr_x:
    ST r0, r0, CL_SUB
    ST r0, r0, MP_ON
    POP lr
    RET
mp_sol:     .word td_per, mp_lin, td_poly, td_q3, 0  ; primero las cuentas exactas, con todos los metodos ...
            .word td_frac, td_si, 0             ; ... y despues las fracciones y los condicionales, que se ajustan a cualquier cosa con mas facilidad

mp_cond:                        ; (de td_si) -> r1 = 1 si se busca sobre columnas nuevas y la condicion de la fila SI_R no vale: tiene que ser un resto o una junta
    LD r1, r0, MP_ON            ;    (un corte en una entrada, o en su cociente, es de los condicionales de siempre: aca encajaba de casualidad)
    JZ r1, mpc_x
    LD r1, r0, SI_R
    LD r1, r1, 0
    MOV r2, r1
    SLTI r2, 3
    JZ r2, mpc_x                ; (de dos columnas: no ; r1 no es 0)
    LD r2, r1, MP_C
    LD r2, r2, MP_O
    LI r1, 0
    MOV r3, r2
    SEQI r3, OP_MOD
    JNZ r3, mpc_x
    LD r1, r0, MP_N0            ; con una sola entrada, lo que se junta son pedazos: no
    SEQI r1, 1
    JNZ r1, mpc_x
    MOV r1, r2
    SEQI r1, OP_DIV
    SEQI r2, 0
    OR r1, r2
mpc_x:
    RET

mp_filas:                       ; (de fr_todas) un condicional sobre 3 columnas: las cuentas de 2 entradas (fr_tab2), con las dos que no son la condicion -> r1 = las filas
    LI r1, fr_tab2
    LD r4, r0, SI_CO
    MOV r2, r4
    SEQI r2, 2                  ; a b: asi como estan
    JNZ r2, mpf_x
    MOV r5, r4                  ; a c: b pasa a ser c ; b c: tambien a pasa a ser b
    SEQI r5, 0
    LI r2, 17
mpf_l:
    ADDI r2, -1
    LD r1, r2, fr_tab2
    MOV r3, r1
    ANDI r3, 3
    SEQI r3, 3
    JNZ r3, mpf_g               ; no hay ; fin
    MOV r3, r1
    SHRI r3, 4
    SHLI r3, 4                  ; (16 si es de dos)
    JNZ r3, mpf_1
    MOV r3, r1
    AND r3, r4
mpf_1:
    ADD r1, r3
    ADD r1, r5
mpf_g:
    ST r1, r2, MP_FI
    JNZ r2, mpf_l
    LI r1, MP_FI
mpf_x:
    RET

mp_det:                         ; r1 = columna que se cambia por la salida (5 = ninguna) -> r1 = determinante de MP_M
    LI r2, 5
mpd_c:
    ADDI r2, -1
    MOV r3, r2
    MODI r3, 3
    ST r3, r2, MP_CO
    JNZ r2, mpd_c
    LI r3, 3
    ST r3, r1, MP_CO
    ST r3, r1, MP_CO+3
    LI r7, 3
    LI r8, 0
mpd_p:
    ADDI r7, -1
    LD r2, r7, MP_CO
    LD r3, r7, MP_CO+1
    LD r4, r7, MP_CO+2
    LD r5, r3, MP_M+4
    LD r6, r4, MP_M+8
    MUL r5, r6
    LD r6, r4, MP_M+4
    LD r3, r3, MP_M+8
    MUL r6, r3
    SUB r5, r6
    LD r2, r2, MP_M
    MUL r5, r2
    ADD r8, r5
    JNZ r7, mpd_p
    MOV r1, r8
    RET

mp_lin:                         ; y = m1*a + m2*b + m3*c + k con multiplicadores cualquiera: tres diferencias y Cramer -> r1 = 0 si instalo
    PUSH lr
    CALL fr_ini
    LI r1, 1
mln_t:                          ; los ejemplos t, t+1, t+2 (tantos como entradas) menos el 0
    ST r1, r0, MP_P
    LD r2, r0, TD_N
    ADD r1, r2
    LD r2, r0, TD_NT
    SLT r2, r1
    JNZ r2, sal_1
    LI r1, 12
mln_z:
    ADDI r1, -1
    ST r0, r1, MP_M
    JNZ r1, mln_z
    LI r1, 1                    ; (con menos de 3 entradas, las filas que sobran no dicen nada)
    ST r1, r0, MP_M+5
    ST r1, r0, MP_M+10
    LD r8, r0, TD_N
mln_f:
    ADDI r8, -1
    LD r1, r0, MP_P
    ADD r1, r8
    CALL td_ex
    MOV r9, r1
    LI r1, 0
    CALL td_ex
    MOV r5, r8
    SHLI r5, 2
    LD r6, r0, TD_N
    MOV r7, r5
    ADDI r7, 3                  ; la salida va en la cuarta
mln_c:
    MOV r2, r9
    ADD r2, r6
    LD r2, r2, 0
    MOV r3, r1
    ADD r3, r6
    LD r3, r3, 0
    SUB r2, r3
    ST r2, r7, MP_M
    ADDI r6, -1
    MOV r7, r5
    ADD r7, r6
    MOV r2, r6
    SHRI r2, 31
    JZ r2, mln_c
    JNZ r8, mln_f
    LI r1, 5
    CALL mp_det
    JNZ r1, mln_d
    LD r1, r0, MP_P             ; no alcanzan: los que siguen
    ADDI r1, 1
    JMP mln_t
mln_d:                          ; determinante = impar * 2^s ; m = (determinante de su columna / 2^s) * (1 / impar): sale bien aunque las cuentas no entren en 32 bits
    LI r4, 0
mln_2:
    MOV r2, r1
    ANDI r2, 1
    JNZ r2, mln_i
    SHRI r1, 1
    ADDI r4, 1
    JMP mln_2
mln_i:
    ST r4, r0, MP_DS
    MOV r2, r1                  ; el inverso de un impar, por Newton: 3, 6, 12, 24, 48 bits
    LI r4, 4
mln_v:
    MOV r3, r1
    MUL r3, r2
    LI r5, 2
    SUB r5, r3
    MUL r2, r5
    ADDI r4, -1
    JNZ r4, mln_v
    ST r2, r0, MP_DT
    LI r1, 0
    CALL td_ex
    LD r2, r0, TD_N
    ADD r2, r1
    LD r11, r2, 0               ; la constante: y0 - m1*a0 - m2*b0 - m3*c0
    MOV r10, r1
    LI r9, 3
mln_j:
    ADDI r9, -1
    MOV r1, r9
    CALL mp_det
    LD r2, r0, MP_DS
    SHR r1, r2
    LD r3, r0, MP_DT
    MUL r1, r3
    SHL r1, r2                  ; m, con signo: quedan 32 - s bits
    SHR r1, r2
    LI r3, 32768
    SHLI r3, 16
    SHR r3, r2
    XOR r1, r3
    SUB r1, r3
    ST r1, r9, Q3_M0
    MOV r2, r10
    ADD r2, r9
    LD r2, r2, 0
    MUL r2, r1
    SUB r11, r2
    JNZ r9, mln_j
    ST r11, r0, Q3_C
    ST r0, r0, Q3_T0            ; se instala, se comprueba y se muestra como las de td_q3: a, b, c
    LI r1, 1
    ST r1, r0, Q3_T1
    LI r1, 9
    ST r1, r0, Q3_T2
    CALL td_inst_q3
    POP lr
    RET

mp_adiv:                        ; r1 = fila de MP_TB (255: ninguna) -> r1 = 0 si la regla instalada da su salida
    PUSH lr
    MOV r2, r1
    SEQI r2, 255
    JNZ r2, sal_0
    LD r3, r0, MP_NC
    ST r3, r0, RZ_N
    MOV r2, r3
    ADDI r2, 1
    MUL r1, r2
    ADDI r1, MP_TB
    LI r2, RZ_X
    CALL copiar
    LD r1, r1, 0
    PUSH r1
    CALL rz_run
    POP r2
    SUB r1, r2
    POP lr
    RET

mp_sin:                         ; r1, r2 = filas (255: ninguna): busca una regla sin mirarlas -> r1 = 0 si la hay y las adivina
    PUSH lr
    ST r1, r0, MP_H
    ST r2, r0, MP_G
    CALL mp_mision
    CALL mp_resolver
    JNZ r1, sal_x
    LD r1, r0, MP_H
    CALL mp_adiv
    JNZ r1, sal_x
    LD r1, r0, MP_G
    CALL mp_adiv
    POP lr
    RET

mp_loo:                         ; se pone a prueba -> r1 = 0 si pasa
    PUSH lr
    ST r0, r0, MP_F
mpo_l:                          ; cada ejemplo, escondido, lo tiene que adivinar (medido: con un solo error, la mitad eran casuales)
    LD r1, r0, MP_F
    LI r2, 255
    CALL mp_sin
    JNZ r1, sal_x
    LD r1, r0, MP_F
    ADDI r1, 1
    ST r1, r0, MP_F
    LD r2, r0, TK_K
    SLT r1, r2
    JNZ r1, mpo_l
    LD r1, r0, MP_FA            ; y con las cuentas exactas y 10 ejemplos o mas, tambien de a dos: ninguna parte de la regla sale de solo dos ejemplos
    SLTI r2, 10
    OR r1, r2
    JNZ r1, sal_0
mpo_2:
    LD r1, r0, MP_F
    ADDI r1, -1
    ST r1, r0, MP_F
    ST r1, r0, MP_E
    JZ r1, sal_x
mpo_3:
    LD r2, r0, MP_E
    JZ r2, mpo_2
    ADDI r2, -1
    ST r2, r0, MP_E
    LD r1, r0, MP_F
    CALL mp_sin
    JZ r1, mpo_3
    POP lr
    RET

mp_volver:                      ; los ejemplos y las entradas, los de la persona
    LD r1, r0, MP_N0
    ST r1, r0, TK_NIN
    LI r1, CZ_MG
    LI r2, MGEN
    LI r3, 96
    JMP copiar

mp_prueba:                      ; -> r1 = 0 si con el metodo MP_T hay una regla y pasa la prueba: queda instalada, entera
    PUSH lr
    CALL mp_armar
    JNZ r1, sal_x
    LD r1, r0, MP_NC
    SLTI r1, 4
    JZ r1, sal_1
    CALL mp_tabla
    JNZ r1, sal_x
    CALL mpq_r
    JNZ r1, mpq_no
    CALL mp_loo
    JNZ r1, mpq_no
    CALL mpq_r                  ; otra vez con todos
    JNZ r1, mpq_no
    CALL lp_permutar            ; sus modulos leen las columnas nuevas
    JNZ r1, mpq_no
    LI r1, P_EST
    LI r2, MF_BK
    LI r3, 160
    CALL copiar
    CALL mp_volver
    CALL mp_armar               ; los pasos, en los primeros slots, y los modulos de la regla despues
    LI r9, 0
    LD r10, r0, MP_S
mpq_s:
    LD r1, r9, MF_BK
    JZ r1, mpq_n
    MOV r2, r10
    SLTI r2, NSLOT
    JZ r2, mpq_no
    ST r1, r10, P_EST
    LD r1, r9, MF_BK+8
    ST r1, r10, P_NC
    MOV r1, r9
    SHLI r1, 4
    LI r2, MF_BK+32
    ADD r1, r2
    MOV r2, r10
    SHLI r2, 4
    ADDI r2, P_MODS
    LI r3, 16
    CALL copiar
    ADDI r10, 1
mpq_n:
    ADDI r9, 1
    MOV r1, r9
    SLTI r1, NSLOT
    JNZ r1, mpq_s
    ST r0, r0, V_DOS
    CALL evaluar                ; la regla entera, con los ejemplos de la persona
    JNZ r1, mpq_no
    CALL validar_prueba
    JZ r1, sal_x
mpq_no:
    CALL mp_volver
    JMP sal_1
mpq_r:
    LI r1, 255
    MOV r2, r1
    JMP mp_sin

mp_empezar:
    PUSH lr
    LI r1, MGEN
    LI r2, CZ_MG
    LI r3, 96
    CALL copiar
    LD r1, r0, TK_NIN
    ST r1, r0, MP_N0
    LD r1, r0, PER_SUG
    ST r1, r0, MP_PS
    LD r1, r0, RE_NH
    ST r1, r0, MP_NH
    LI r1, 7
    ST r1, r0, RZ_CH
    ST r0, r0, MP_VIA
    ST r0, r0, LP_P
    ST r0, r0, LP_P2
    POP lr
    RET

mp_listo:                       ; r1 = 0 si hay regla ; las sugerencias eran de las columnas nuevas: no sirven
    PUSH lr
    PUSH r1
    ST r0, r0, TK_HINT
    ST r0, r0, TK_H2
    LD r2, r0, MP_NH
    ST r2, r0, RE_NH
    LI r2, 15
    ST r2, r0, RE_ON            ; tras una correccion, el mismo metodo se prueba primero
    ST r0, r0, PER_SUG
    JZ r1, mpz_x
    ST r0, r0, RE_ON
    ST r0, r0, DR_SHOW          ; (una que no paso la prueba lo dejo puesto)
    LD r2, r0, MP_PS
    ST r2, r0, PER_SUG
    CALL mp_id
mpz_x:
    POP r1
    POP lr
    RET

mp_tiempo:                      ; -> r1 = 1 si no queda tiempo para probar otro
    LD r2, r0, CLOCK
    LIW r1, MP_LIM
    SLT r1, r2
    RET

mp_otra:                        ; (tras una correccion) el mismo metodo -> r1 = 0 si sigue sirviendo
    PUSH lr
    LD r1, r0, MP_VIA
    PUSH r1
    CALL mp_empezar
    POP r1
    ST r1, r0, MP_VIA
    ST r0, r0, MP_FA
    CALL mp_prueba
    JZ r1, mpt_x
    LI r1, 5
    ST r1, r0, MP_FA
    CALL mp_prueba
mpt_x:
    CALL mp_listo
    POP lr
    RET

mp_hay:                         ; -> r1 = 0 si vale la pena: no es una busqueda interna, hay 8 ejemplos o mas (10 con fracciones y condicionales)
    LD r2, r0, MP_FA            ;    y 4 salidas distintas o mas (con 2 o 3 es un escalon o una tabla: partir en k encaja de casualidad)
    SHRI r2, 1
    ADDI r2, 8
    LD r1, r0, PQ_ON            ; tk65: si pregunta el, recien con 11 (con pocos ejemplos salen casuales)
    JZ r1, mph_1
    LI r2, 11
mph_1:
    LD r3, r0, TK_K
    MOV r1, r3
    SLT r1, r2
    LD r2, r0, CL_SUB
    OR r1, r2
    JNZ r1, mph_x
    LD r6, r0, TK_NIN
    ADDI r6, 1
    MUL r3, r6                  ; la salida del ejemplo m (1..) esta en MGEN + 3 + m * r6
    LI r4, 0
mph_i:
    MOV r7, r3
mph_j:
    SUB r7, r6
    JZ r7, mph_d
    LD r1, r3, MGEN+3
    LD r2, r7, MGEN+3
    SUB r1, r2
    JNZ r1, mph_j
    JMP mph_n
mph_d:
    ADDI r4, 1                  ; ninguno de los de antes la tiene
mph_n:
    SUB r3, r6
    JNZ r3, mph_i
    ST r4, r0, MP_DY
    MOV r1, r4
    SLTI r1, 4
mph_x:
    RET

mp_propios:                     ; los que ya tiene, del ultimo que sirvio al mas viejo, en cada entrada ; r1 = 0: con las cuentas exactas, 5: con las demas -> r1 = 0 si uno sirve
    PUSH lr
    ST r1, r0, MP_FA
    CALL mp_hay
    LD r2, r0, MPL
    SEQI r2, 0
    OR r1, r2
    JNZ r1, sal_x
    CALL mp_empezar
    LI r1, mp_plp
    CALL mp_plantillas
    JNZ r1, mpp_x
    LD r2, r0, MP_IX
    ADDI r2, 1
    ST r2, r0, MP_VIA
mpp_x:
    CALL mp_listo
    POP lr
    RET

mp_plantillas:                  ; r1 = lista: prueba cada plantilla con todos sus numeros -> r1 = 0 si una sirve
    PUSH lr
    ST r1, r0, MP_PT
mpl_t:
    LI r1, 4
mpl_z:
    ADDI r1, -1
    ST r0, r1, MP_IX
    JNZ r1, mpl_z
mpl_l:
    LD r8, r0, MP_PT
    LD r8, r8, 0
    JZ r8, sal_1
    LI r9, 0                    ; lugar en la plantilla
    LI r12, 0                   ; pasos que van
mpl_a:
    MOV r1, r8
    ANDI r1, 255
    JZ r1, mpl_b
    LD r3, r9, MP_IX
    MOV r4, r1
    SHRI r4, 3
    SHLI r4, 7                  ; clase y columna
    ANDI r1, 7
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, mpl_m
    MOV r2, r1
    SEQI r2, 7
    JNZ r2, mpl_c               ; el mismo numero que el paso anterior (r7)
    LD r7, r1, mp_lst-4
    ADD r7, r3
    SEQI r1, 4
    JNZ r1, mpl_c               ; de 2 en adelante
    LD r7, r7, 0
mpl_c:
    OR r4, r7
    ST r4, r12, MP_T
    ADDI r12, 1
mpl_d:
    SHRI r8, 8
    ADDI r9, 1
    JMP mpl_a
mpl_m:                          ; un metodo propio entero, con sus columnas corridas
    MULI r3, 5
    LI r5, 4
mpl_e:
    LD r1, r3, MPL_D
    JZ r1, mpl_d
    ADD r1, r4
    ST r1, r12, MP_T
    ADDI r12, 1
    LD r2, r3, MPL_D            ; la columna no puede pasar de 3
    XOR r1, r2
    ANDI r1, 512
    JNZ r1, mpl_x
    ADDI r3, 1
    ADDI r5, -1
    JNZ r5, mpl_e
    JMP mpl_d
mpl_b:
    ST r0, r12, MP_T
    SLTI r12, 5
    JZ r12, mpl_x
    CALL mp_tiempo
    JNZ r1, sal_x
    CALL mp_prueba
    JZ r1, sal_x
mpl_x:                          ; el numero que sigue: cambia primero el del ultimo paso
    LD r5, r0, MP_PT
    LD r5, r5, 0
    LI r6, 4
mpl_n:
    JZ r6, mpl_s
    ADDI r6, -1
    MOV r1, r6
    SHLI r1, 3
    MOV r2, r5
    SHR r2, r1
    ANDI r2, 7
    JZ r2, mpl_n
    MOV r1, r2
    SEQI r1, 1
    LD r2, r2, mp_len-4
    JZ r1, mpl_v
    LD r2, r0, MPL
mpl_v:
    LD r1, r6, MP_IX
    ADDI r1, 1
    ST r1, r6, MP_IX
    SLT r1, r2
    JNZ r1, mpl_l
    ST r0, r6, MP_IX
    JMP mpl_n
mpl_s:
    LD r1, r0, MP_PT
    ADDI r1, 1
    ST r1, r0, MP_PT
    JMP mpl_t

; plantillas: un byte por paso (el primero en los bits bajos) = clase << 5 | columna << 3 | 4 | de donde sale el numero
;    0: de 2 a 100   1: de mp_num   2: operacion   3: el mismo que el paso anterior
;    sin el 4:  columna << 3 | 1  = un metodo propio entero, desde esa columna
mp_lst:     .word 2, mp_num, mp_ops
mp_len:     .word 99, 19, 3, 1
mp_num:     .word 2, 10, 60, 7, 1, 3, 5, 12, 24, 100, 4, 30, 6, 8, 9, 15, 20, 25, 50
mp_ops:     .word OP_ADD, OP_MUL, OP_SUB
mp_plp:     .word 0x01, 0x09, 0x11, 0                           ; los propios, como estan
mp_plm:     .word 0x0186, 0x018E, 0x0196, 0x0986, 0x098E, 0x018686, 0x01868E      ; juntar y despues uno propio
            .word 0x0101, 0x0901, 0x1101, 0x0109, 0x8601, 0x8E01, 0x9601, 0x8609, 0x8E09, 0x0501, 0x0D01, 0x1501, 0x0105, 0x0905, 0
mp_pls:     .word mp_pl1, mp_pl2, mp_pl3
mp_pl1:     .word 0x25, 0x05, 0x04, 0x24, 0x8605, 0x0505, 0x0D05, 0
mp_pl2:     .word 0x86, 0x8E, 0x25, 0x2D, 0x05, 0x0D, 0x0586, 0x2586, 0x4DA6, 0x6DA6, 0x4F45, 0x6F65
            .word 0x8E05, 0x9605, 0x860D, 0x960D, 0x8605, 0x8E0D, 0x0486, 0
mp_pl3:     .word 0x86, 0x8E, 0x96, 0x45, 0x4D, 0x55, 0x65, 0x6D, 0x75, 0x8686, 0x868E, 0x8696
            .word 0x0586, 0x0D86, 0x058E, 0x0D8E, 0x0596, 0x0D96, 0x8645, 0x8665, 0x8E4D, 0x8E6D, 0x9655, 0x9675
            .word 0x058686, 0x05868E, 0x574F45, 0

mp_buscar:                      ; (cuando nada sirvio) arma un metodo nuevo: r1 = 0, antes de la segunda pasada, con las cuentas exactas ; 5, al final, con las demas -> r1 = 0 si lo encontro
    PUSH lr
    ST r1, r0, MP_FA
    CALL mp_hay
    JNZ r1, sal_x
    CALL mp_empezar
    LD r2, r0, MP_DY
    SHLI r2, 1
    LD r1, r0, TK_K
    SLT r1, r2                  ; 0 = la mitad de las salidas o mas se repiten: los ejemplos dicen poco, y las exactas quedan para el final (antes, todo lo de siempre)
    LD r2, r0, MP_FA
    JNZ r2, mpb_2
    XORI r1, 1
    JNZ r1, mpb_x
    CALL mpb_e
    JMP mpb_x
mpb_2:
    PUSH r1
    LI r1, str_mp0
    CALL pq_puts                ; tk65: (no, si va a pedir otro ejemplo)
    POP r1
    JNZ r1, mpb_3
    ST r0, r0, MP_FA
    CALL mpb_e
    JZ r1, mpb_x
    LI r1, 5
    ST r1, r0, MP_FA
    CALL mpb_t
    JMP mpb_x
mpb_3:                          ; tk63: (ya paso el buscador de columnas) al reves
    CALL mpb_t
    JZ r1, mpb_x
    ST r0, r0, MP_FA
    CALL mpb_e
mpb_x:
    CALL mp_listo
    POP lr
    RET
mpb_e:                          ; las exactas: primero sin pasos (mp_lin: precios grandes)
    PUSH lr
    ST r0, r0, MP_T
    CALL mp_prueba
    JZ r1, sal_x
    JMP mpb_u
mpb_t:
    PUSH lr
mpb_u:
    LD r1, r0, MP_N0
    LD r1, r1, mp_pls-1
    CALL mp_plantillas
    JZ r1, sal_x
    LD r2, r0, MPL              ; y con los que ya tiene como pieza de otros
    JZ r2, sal_x
    LI r1, mp_plm
    CALL mp_plantillas
    POP lr
    RET

mp_guardar:                     ; (al salir, regla confirmada) el metodo pasa a ser el primero de la lista
    PUSH lr
    LD r8, r0, MP_VIA
    JZ r8, mpg_n
    MOV r1, r8                  ; ya lo tenia: queda como estaba (en este problema pudo servir con las columnas corridas)
    MULI r1, 5
    ADDI r1, MPL_D-5
    LI r2, MP_T
    LI r3, 5
    CALL copiar
    JMP mpg_m
mpg_n:                          ; nuevo ; si la lista esta llena se olvida el que hace mas que no sirve
    ST r0, r0, MP_T+4
    LD r8, r0, MPL
    MOV r1, r8
    SLTI r1, MPL_MAX
    ADD r8, r1
    ST r8, r0, MPL
    LD r1, r0, MP_T+1           ; si es partir una sola columna, se guarda como de la primera: asi sirve en cualquiera
    LD r2, r0, MP_T
    MOV r3, r2
    SHRI r3, 11
    OR r1, r3
    JNZ r1, mpg_m
    ANDI r2, 65151
    ST r2, r0, MP_T
mpg_m:
    MULI r8, 5
mpg_l:                          ; los de adelante se corren un lugar
    ADDI r8, -1
    MOV r1, r8
    SLTI r1, 5
    JNZ r1, mpg_f
    LD r1, r8, MPL_D-5
    ST r1, r8, MPL_D
    JMP mpg_l
mpg_f:
    LI r1, MP_T
    LI r2, MPL_D
    LI r3, 5
    CALL copiar
    LD r1, r0, MPL_D+4          ; veces que sirvio
    ADDI r1, 1
    ST r1, r0, MPL_D+4
    PUSH r1
    CALL tk_escribir
    LI r1, str_mp4
    CALL puts
    LD r1, r0, MPL
    CALL putn
    LI r1, str_mp5
    CALL puts
    POP r1
    CALL putn
    LI r1, str_mp6
    CALL puts
    POP lr
    RET

mp_letra:                       ; r1 = palabra con el canal -> imprime su letra (c0 = a, c1 = b ...)
    ANDI r1, 65535
    ADDI r1, 97-CH
    JMP putc

mp_ver:                         ; "   arme un metodo nuevo: b = a div 60 ; c = a mod 60" y como le fue en la prueba
    PUSH lr
    LI r1, str_mp1
    LD r2, r0, MP_VIA
    JZ r2, mpv_1
    LI r1, str_mp2
mpv_1:
    CALL puts
    LI r9, 0
mpv_l:
    MOV r10, r9
    SHLI r10, 4
    LD r1, r10, P_MODS+3
    CALL mp_letra
    LI r1, str_mp7
    CALL puts
    LD r1, r10, P_MODS
    CALL mp_letra
    LD r1, r10, P_MODS+2
    SHRI r1, 24
    LI r2, str_drp              ; " + "
    SEQI r1, OP_ADD
    JNZ r1, mpv_o
    LD r1, r10, P_MODS+2
    SHRI r1, 24
    LI r2, str_drn              ; " - "
    SEQI r1, OP_SUB
    JNZ r1, mpv_o
    LD r1, r10, P_MODS+2
    SHRI r1, 24
    LI r2, str_drt              ; "*"
    SEQI r1, OP_MUL
    JNZ r1, mpv_o
    LD r1, r10, P_MODS+2
    SHRI r1, 24
    LI r2, str_drm              ; " mod "
    SEQI r1, OP_MOD
    JNZ r1, mpv_o
    LI r2, str_mp8              ; " div "
mpv_o:
    MOV r1, r2
    CALL puts
    LD r1, r10, P_MODS+1
    MOV r2, r1
    SHRI r2, 24
    SEQI r2, OP_LI
    JZ r2, mpv_c
    ANDI r1, 65535
    CALL putn
    JMP mpv_s
mpv_c:
    CALL mp_letra
mpv_s:
    ADDI r9, 1
    LD r1, r0, MP_S
    SUB r1, r9
    JZ r1, mpv_f
    LI r1, str_mp9
    CALL puts
    JMP mpv_l
mpv_f:
    LI r1, str_mpa
    CALL puts
    POP lr
    RET
str_mp0:    .str "(con los metodos que tengo no sale: pruebo armar uno nuevo)\n"
str_mp1:    .str "   arme un metodo nuevo: "
str_mp2:    .str "   con un metodo que arme yo: "
str_mp3:    .str " metodo(s) propio(s).\n"
str_mp4:    .str "[guardado: ahora tengo "
str_mp5:    .str " metodo(s) propio(s); este ya sirvio "
str_mp6:    .str " vez(veces)]\n"
str_mp7:    .str " = "
str_mp8:    .str " div "
str_mp9:    .str " ; "
str_mpa:    .str "\n   (lo puse a prueba: escondi los ejemplos de a uno y los adivino todos)\n"
str_mpd:    .str "Tengo "
str_mpe:    .str "(con 10 ejemplos o mas tengo mas para probar)\n"

; =====================================================================
;  tk63: BUSCADOR DE COLUMNAS.  Con pasos (partir un numero, juntar dos, cambiar de base...) arma columnas nuevas y mira si la salida
;  es una suma de columnas con multiplicadores enteros.  Un ESQUELETO dice que clase de paso va en cada lugar (hasta 6); el buscador
;  recorre todas las maneras de completarlo: que columnas, que numeros.  La cuenta va modulo 65521: unas mil instrucciones por intento.
;     Lo que cumple todos los ejemplos no alcanza: tiene que ser mas corto que lo que explica (cr_punt), sin pasos de mas (cr_usado),
;  y ninguna parte puede salir de uno o dos ejemplos (se esconden de a dos).  Gana la mas sencilla; si hay otra que tambien cumple y
;  da distinto en alguna entrada, se pregunta por esa entrada.
;     LO APRENDIDO ES UN PASO MAS: cada regla confirmada se guarda (los pasos y la suma final) y entra en los esqueletos como un paso
;  nuevo (P: la regla entera, Q: su comienzo), sobre las columnas que sean.  Asi lo que aprende sirve para llegar a cosas mas largas.
; =====================================================================
.equ CR_PR,    65521
.equ CR_V,     0x4800           ; 15 columnas de 48: filas 0..19 los ejemplos, 20..47 las entradas de sondeo
.equ CR_Y,     0x4AD0           ; la salida
.equ CR_B,     0x4D10           ; la eliminacion: hasta 8 filas de 8
.equ CR_W,     0x4D50           ; la fila que se mira
.equ CR_W0,    0x4D58           ; la primera fila (se resta: asi no hace falta la constante)
.equ CR_PT,    0x4D60           ; direccion de cada columna que entra en la cuenta ; la ultima, la salida
.equ CR_ID,    0x4D68           ; que columna es
.equ CR_PV,    0x4D70           ; el pivote de cada fila de CR_B
.equ CR_MU,    0x4D78           ; multiplicadores
.equ CR_MX,    0x4D80           ; cota de cada columna (16)
.equ CR_SR,    0x4D90           ; de que columna salio (16)
.equ CR_P1,    0x4DA0           ; lo que dan en los sondeos la mejor regla, otra que tambien cumple, y la que se mira (28 cada una)
.equ CR_P2,    0x4DBC
.equ CR_P3,    0x4DD8
.equ CR_GN,    0x4DF4           ; por nivel: el generador ...
.equ CR_LN,    0x4DFB           ; ... columnas, marcas y ultimo numero al entrar ...
.equ CR_LF,    0x4E02
.equ CR_LU,    0x4E09
.equ CR_PI,    0x4E10           ; ... la posicion: columna, otra columna, numero de la lista, corrimiento ...
.equ CR_PJ,    0x4E17
.equ CR_PQ,    0x4E1E
.equ CR_PO,    0x4E25
.equ CR_TK,    0x4E2C           ; ... y el numero y el corrimiento que salieron
.equ CR_TC,    0x4E33
.equ CS_KD,    0x4E3A           ; el paso en curso: clase, columnas, numero, corrimiento (o el otro numero, o la operacion)
.equ CS_I,     0x4E3B
.equ CS_J,     0x4E3C
.equ CS_K,     0x4E3D
.equ CS_C,     0x4E3E
.equ CR_F0,    0x4E3F           ; filas en que se hace: desde, cuantas
.equ CR_FN,    0x4E40
.equ CR_NC,    0x4E41           ; columnas que hay
.equ CR_FL,    0x4E42           ; marcas: bit c = la columna c es una suma de otras (no entra en la cuenta) ; bit 16 + c = ya la uso un paso
.equ CR_UK,    0x4E43           ; el ultimo numero usado
.equ CR_RK,    0x4E44           ; los dos numeros del ultimo cambio de base
.equ CR_RC,    0x4E45
.equ CR_K,     0x4E46           ; ejemplos
.equ CR_NI,    0x4E47           ; entradas
.equ CR_M,     0x4E48           ; columnas en la cuenta
.equ CR_NB,    0x4E49           ; rango
.equ CR_H1,    0x4E4A           ; ejemplos escondidos
.equ CR_H2,    0x4E4B
.equ CR_KT,    0x4E4C           ; la constante
.equ CR_LV,    0x4E4D           ; nivel
.equ CR_LEN,   0x4E4E           ; pasos del esqueleto
.equ CR_ARB,   0x4E4F           ; 1 = cada columna se usa en un solo paso
.equ CR_LGD,   0x4E50           ; 4 * log2 de lo que dice cada salida
.equ CR_HAY,   0x4E51           ; 1 = hay una regla ; puntaje, y los de la otra
.equ CR_PM,    0x4E52
.equ CR_HO,    0x4E53
.equ CR_PA,    0x4E54
.equ CR_PP,    0x4E55           ; puntaje de la que se mira ; el de sus pasos solos
.equ CR_PS,    0x4E56
.equ CR_TOP,   0x4E57           ; reloj en que se corta
.equ CR_IX,    0x4E58           ; esqueleto en curso ; etapa: 0 lo aprendido, 1 con sus numeros, 2 lo de siempre
.equ CR_ET,    0x4E59
.equ CR_SX,    0x4E5A           ; etapa y esqueleto de la mejor
.equ CR_LA,    0x4E5B           ; lista de numeros y cuantos
.equ CR_NV,    0x4E5C           ; entradas de sondeo que valen
.equ CR_NVI,   0x4E5D           ; numeros ya vistos al puntuar
.equ CR_ON,    0x4E5E           ; 1 = la regla instalada es de este buscador
.equ CR_SEG,   0x4E5F           ; 1 = seguir desde las posiciones guardadas
.equ CR_NQ,    0x4E60           ; largo de cada lista (10)
.equ CR_VI,    0x4E6A           ; numeros ya vistos (12)
.equ CR_AC,    0x4E76           ; la regla que se mira, escrita en pasos (32)
.equ CR_BE,    0x4E96           ; la mejor (32) ; queda la instalada
.equ CP_PT,    0x4EB6           ; (pasos de una regla aprendida) palabra, cuantos faltan, columnas al entrar, entradas, y la columna de cada entrada
.equ CP_N,     0x4EB7
.equ CP_N0,    0x4EB8
.equ CP_NI,    0x4EB9
.equ CP_MP,    0x4EBA
.equ CP_H,     0x4EBD
.equ CP_F,     0x4EBE
.equ CR_NP,    28
.equ CR_SEG0,  30000000         ; pasos que sigue despues de encontrar una (por si hay otra mas sencilla)
.equ KS, 0
.equ KD, 1
.equ KJ, 2
.equ KM, 3
.equ KX, 4
.equ KZ, 5
.equ KW, 6
.equ KN, 7
.equ KR, 8
.equ KL, 9
.equ KP, 10
.equ KF, 11
.equ KQ, 12

; ---- un paso ----------------------------------------------------------
cr_paso:                        ; el paso CS_* en CR_FN filas desde CR_F0 -> r1 = 0 si sirve ; una o dos columnas mas (con sus marcas y cotas)
    PUSH lr
    LD r12, r0, CR_NC
    MOV r2, r12
    SLTI r2, 14
    JZ r2, sal_1
    LD r9, r0, CR_F0
    ADDI r9, CR_V
    MULI r12, 48
    ADD r12, r9                 ; r12 = la columna nueva
    LD r10, r0, CS_I
    MULI r10, 48
    ADD r10, r9                 ; r10 = columna i
    LD r11, r0, CS_J
    MULI r11, 48
    ADD r11, r9                 ; r11 = columna j
    LD r13, r0, CR_FN
    LD r7, r0, CS_K
    LD r8, r0, CS_C
    LI r5, 0
    LI r6, 0                    ; al final, 0 = no sirve
    LD r2, r0, CS_KD
    LD r2, r2, crp_tab
    JR r2
crp_tab:    .word crp_s, crp_d, crp_j, crp_j, crp_j, crp_z, crp_w, crp_n, crp_r, crp_l, crp_p, crp_f, crp_p

crp_s:                          ; partir: (i + c) div k  y al lado  (i + c) mod k
    ST r7, r0, CR_UK
    LD r5, r10, 0
    ADD r5, r8
    DIV r5, r7                  ; (el primer cociente: si son todos iguales no sirve)
crs_l:
    LD r1, r10, 0
    ADD r1, r8
    MOV r2, r1
    DIV r1, r7
    MOD r2, r7
    ST r1, r12, 0
    ST r2, r12, 48
    SUB r1, r5
    OR r6, r1
    ADDI r10, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crs_l
    LD r3, r0, CS_I
    LD r1, r3, CR_MX
    ADD r1, r8
    DIV r1, r7
    ADDI r7, -1
    LD r5, r0, CR_FL            ; la columna partida sobra (es k * cociente + resto) ; si era una suma, sobra la primera que se sumo
    MOV r2, r5
    SHR r2, r3
    ANDI r2, 1
    MOV r4, r3
    JZ r2, crs_h
    LD r4, r3, CR_SR
crs_h:
    LI r2, 1
    SHL r2, r4
    OR r5, r2
crp_2:                          ; dos columnas: cotas r1 y r7, marcas r5
    LD r4, r0, CR_NC
    ST r1, r4, CR_MX
    ST r7, r4, CR_MX+1
    LD r3, r0, CS_I
    ST r3, r4, CR_SR
    ST r3, r4, CR_SR+1
    ADDI r4, 2
    ST r4, r0, CR_NC
    LUI r2, 1
    SHL r2, r3
    OR r5, r2                   ; i ya se uso
    ST r5, r0, CR_FL
crp_x:                          ; r6 = 0: no sirve (en los sondeos no importa)
    LD r1, r0, CR_F0
    OR r1, r6
    JZ r1, sal_1
    JMP sal_0

crp_d:                          ; i div j  y  i mod j ; con c = 1, para arriba: (i + j - 1) div j
    LD r1, r10, 0
    LD r3, r11, 0
    LD r4, r0, CR_F0
    OR r4, r3
    JZ r4, sal_1                ; dividir por 0
    MOV r4, r3
    ADDI r4, -1
    MUL r4, r8
    ADD r1, r4
    MOV r2, r1
    DIV r1, r3
    MOD r2, r3
    ST r1, r12, 0
    ST r2, r12, 48
    LD r3, r0, CR_NC
    MULI r3, 48
    LD r4, r0, CR_F0
    ADD r3, r4
    LD r3, r3, CR_V             ; el primer cociente
    SUB r1, r3
    OR r6, r1
    ADDI r10, 1
    ADDI r11, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crp_d
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    LD r7, r0, CS_J
    LD r7, r7, CR_MX
    LD r5, r0, CR_FL
    JMP crp_2

crp_j:                          ; juntar: i + j, i - j, j - i, i * j, el mayor, la distancia
    MOV r1, r8
    SLTI r1, 4
    JZ r1, crx
    MOV r1, r8
    SEQI r1, 2
    JZ r1, crj_1
    MOV r1, r10
    MOV r10, r11
    MOV r11, r1
crj_1:
    LD r1, r8, crj_ops
    ST r1, r0, crj_op           ; (la instruccion, como td_alu)
crj_l:
    LD r1, r10, 0
    LD r2, r11, 0
crj_op:     .word 0
    ST r1, r12, 0
    OR r6, r1
    ADDI r10, 1
    ADDI r11, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crj_l
crj_f:
    SHRI r6, 31                 ; alguna negativa: no sirve
    XORI r6, 1
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    LD r2, r0, CS_J
    LD r2, r2, CR_MX
    MOV r3, r8
    SEQI r3, 1
    JNZ r3, crj_m               ; i - j: a lo sumo i
    MOV r3, r8
    SEQI r3, 3
    JNZ r3, crj_p
    ADD r1, r2                  ; (tambien para el mayor y la distancia: es una cota)
    MOV r3, r8
    SEQI r3, 2
    JZ r3, crj_m
    MOV r1, r2                  ; j - i
    JMP crj_m
crj_p:
    MUL r1, r2
crj_m:
    MOV r7, r8
    SLTI r7, 3                  ; suma o resta: es una suma de otras
    LD r2, r0, CS_KD
    SEQI r2, KM
    JNZ r2, crp_1
    ORI r7, 6
    JMP crp_1
crj_ops:    .word 0x04120000, 0x05120000, 0x05120000, 0x06120000    ; ADD r1, r2 ; SUB ; SUB ; MUL
crx:
    MOV r7, r8
    ADDI r7, -4                 ; 0 = el mayor ; 1 = la distancia
crx_l:
    LD r1, r10, 0
    LD r2, r11, 0
    MOV r3, r1
    SLT r3, r2
    JZ r3, crx_o
    MOV r4, r1
    MOV r1, r2
    MOV r2, r4
crx_o:
    MUL r2, r7
    SUB r1, r2
    ST r1, r12, 0
    ADDI r10, 1
    ADDI r11, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crx_l
    JMP crj_f

crp_z:                          ; 1 si  i mod k = c, si no 0
    LD r1, r10, 0
    MOD r1, r7
    SEQ r1, r8
    ST r1, r12, 0
    ADD r6, r1
    ADDI r10, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crp_z
    LD r1, r0, CR_FN
    SUB r1, r6
    MUL r6, r1                  ; todos 0 o todos 1: no sirve
    LI r1, 1
    LI r7, 0
    JMP crp_1

crp_n:                          ; el mayor entre i y k ; con 3 ejemplos o mas de cada lado
    LD r1, r10, 0
    MOV r2, r1
    SLT r2, r7
    ADD r5, r2
    MOV r3, r7
    SLT r3, r1
    ADD r6, r3
    JZ r2, crn_1
    MOV r1, r7
crn_1:
    ST r1, r12, 0
    ADDI r10, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crp_n
    LD r3, r0, CT_R2            ; tk64
    ADD r5, r3
    ADD r6, r3
    SLTI r5, 3
    SLTI r6, 3
    OR r6, r5
    XORI r6, 1
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    LI r7, 2
    JMP crp_1

crp_r:                          ; cambio de base: (i div k) * c + i mod k
    ST r7, r0, CR_RK
    ST r8, r0, CR_RC
    ST r8, r0, CR_UK
crr_l:
    LD r1, r10, 0
    MOV r2, r1
    DIV r1, r7
    MUL r1, r8
    MOD r2, r7
    ADD r1, r2
    ST r1, r12, 0
    ADDI r10, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crr_l
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    DIV r1, r7
    MUL r1, r8
    ADD r1, r7
    LI r7, 3
    LI r6, 1
    JMP crp_1

crp_l:                          ; i * k + j
    ST r7, r0, CR_UK
crl_l:
    LD r1, r10, 0
    MUL r1, r7
    LD r2, r11, 0
    ADD r1, r2
    ST r1, r12, 0
    ADDI r10, 1
    ADDI r11, 1
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crl_l
    LD r1, r0, CS_I
    LD r1, r1, CR_MX
    MUL r1, r7
    LD r2, r0, CS_J
    LD r2, r2, CR_MX
    ADD r1, r2
    LI r7, 7
    LI r6, 1
crp_1:                          ; una columna: r1 = cota ; r7 = marcas: 1 es una suma de otras, 2 ya se uso i, 4 ya se uso j
    MOV r2, r1
    SHRI r2, 16
    JZ r2, crp_1a
    LI r1, 65535
crp_1a:
    LD r4, r0, CR_NC
    ST r1, r4, CR_MX
    LD r3, r0, CS_I
    ST r3, r4, CR_SR
    LD r5, r0, CR_FL
    MOV r1, r7
    ANDI r1, 1
    SHL r1, r4
    OR r5, r1
    MOV r1, r7
    ANDI r1, 2
    SHLI r1, 15
    SHL r1, r3
    OR r5, r1
    LD r3, r0, CS_J
    ANDI r7, 4
    SHLI r7, 14
    SHL r7, r3
    OR r5, r7
    ST r5, r0, CR_FL
    ADDI r4, 1
    ST r4, r0, CR_NC
    JMP crp_x

crp_w:                          ; la columna i (0 o 1) por cada una de las que entran en la cuenta
    LD r1, r0, CR_NC
    ST r1, r0, CP_N0
    LD r1, r0, CR_FL
    ST r1, r0, CP_F
    ST r0, r0, CP_H
crw_l:
    LD r2, r0, CP_H
    LD r1, r0, CP_N0
    SUB r1, r2
    JZ r1, sal_x                ; (r1 = 0)
    MOV r3, r2
    ADDI r3, 1
    ST r3, r0, CP_H
    LD r1, r0, CP_F
    SHR r1, r2
    ANDI r1, 1
    JNZ r1, crw_l
    LD r1, r0, CS_I
    SUB r1, r2
    JZ r1, crw_l
    ST r2, r0, CS_J
    LI r1, KM
    ST r1, r0, CS_KD
    LI r1, 3
    ST r1, r0, CS_C
    CALL cr_paso
    JZ r1, crw_l
    JMP sal_1

crp_f:                          ; (dentro de una regla aprendida) la suma final como columna: CP_PT = [multiplicadores ..., constante], CS_K cuantos
    LD r3, r0, CP_PT
    ADD r3, r7
    LD r1, r3, 0
    MOV r4, r12
crf_0:
    ST r1, r4, 0
    ADDI r4, 1
    ADDI r13, -1
    JNZ r13, crf_0
crf_t:
    LD r3, r0, CP_PT
    LD r1, r3, 0
    ADDI r3, 1
    ST r3, r0, CP_PT
    JZ r7, crf_f                ; (era la constante)
    ADDI r7, -1
    CALL cr_mult                ; r1 = multiplicador, r2 = columna (en la regla)
    MOV r6, r1
    MOV r1, r2
    CALL cp_col
    MULI r1, 48
    ADD r1, r9
    MOV r4, r12
    LD r13, r0, CR_FN
crf_l:
    LD r2, r1, 0
    MUL r2, r6
    LD r3, r4, 0
    ADD r3, r2
    ST r3, r4, 0
    ADDI r1, 1
    ADDI r4, 1
    ADDI r13, -1
    JNZ r13, crf_l
    JMP crf_t
crf_f:
    LD r13, r0, CR_FN           ; ninguna negativa, y no todas iguales ; r1 = la mayor
    LI r1, 0
    LI r6, 0
    LD r5, r12, 0
crf_m:
    LD r2, r12, 0
    MOV r3, r2
    SUB r3, r5
    OR r6, r3
    MOV r3, r2
    SHRI r3, 31
    OR r7, r3
    MOV r3, r1
    SLT r3, r2
    JZ r3, crf_n
    MOV r1, r2
crf_n:
    ADDI r12, 1
    ADDI r13, -1
    JNZ r13, crf_m
    JZ r7, crf_x
    LI r6, 0
crf_x:
    LD r2, r0, CS_K             ; tk64: (una constante, si es parte de un tope)
    SEQI r2, 0
    OR r6, r2
    LI r7, 1
    LD r2, r0, CR_F0            ; (en los sondeos la cota queda como estaba)
    JZ r2, crp_1
    LD r2, r0, CR_NC
    LD r1, r2, CR_MX
    JMP crp_1

cr_mult:                        ; r1 = columna << 28 | signo << 27 | valor -> r1 = multiplicador con signo, r2 = columna
    MOV r2, r1
    SHRI r2, 28
    MOV r3, r1
    SHLI r1, 5
    SHRI r1, 5
    SHRI r3, 27
    ANDI r3, 1
    JZ r3, crmu_f
    LI r3, 0
    SUB r3, r1
    MOV r1, r3
crmu_f:
    RET

cp_col:                         ; r1 = columna en la regla aprendida -> r1 = columna aca
    LD r2, r0, CP_NI
    MOV r3, r1
    SLT r3, r2
    JZ r3, cpc_n
    LD r1, r1, CP_MP
    RET
cpc_n:
    SUB r1, r2
    LD r2, r0, CP_N0
    ADD r1, r2
    RET

cp_mapa:                        ; r7 = regla (o regla * 8 + corte, con r6 = KQ), r8 = que columnas (en base CP_N0) -> CP_* ; r1 = 0 si vale
    LI r1, 255
    MOV r2, r6
    SEQI r2, KQ
    JZ r2, cpm_p
    MOV r1, r7
    ANDI r1, 7
    SHRI r7, 3
cpm_p:
    LD r3, r7, LB_P             ; la regla: [largo | entradas << 8 | pasos << 12], pasos
    LD r4, r3, 0
    ADDI r3, 1
    ST r3, r0, CP_PT
    MOV r5, r4
    SHRI r5, 12                 ; pasos
    MOV r2, r1
    SLT r2, r5
    JNZ r2, cpm_n
    MOV r1, r5
cpm_n:
    ST r1, r0, CP_N
    SHRI r4, 8
    ANDI r4, 3
    ST r4, r0, CP_NI
cpm_e:                          ; (tk67: entra con r8 = cual, r4 = entradas de la forma, r2 = columnas)
    LI r5, 0
    LD r2, r0, CP_N0
cpm_l:                          ; cada entrada, una columna distinta
    MOV r3, r8
    MOD r3, r2
    DIV r8, r2
    ST r3, r5, CP_MP
    MOV r6, r5
cpm_d:
    JZ r6, cpm_u
    ADDI r6, -1
    LD r1, r6, CP_MP
    SUB r1, r3
    JNZ r1, cpm_d
    LI r1, 1
    RET
cpm_u:
    LD r1, r0, CR_ARB           ; (y que no se haya usado, si cada una se usa una vez)
    JZ r1, cpm_s
    LD r1, r0, CR_FL
    SHRI r1, 16
    SHR r1, r3
    ANDI r1, 1
    JNZ r1, cpm_f
cpm_s:
    ADDI r5, 1
    MOV r1, r5
    SUB r1, r4
    JNZ r1, cpm_l
cpm_f:
    RET

cp_dec:                         ; r1 = palabra de un paso (clase | i | j | c | k, de los bits altos a los bajos) -> CS_* (las columnas, sin cambiar)
    MOV r2, r1
    ANDI r2, 1023
    ST r2, r0, CS_K
    MOV r2, r1
    SHRI r2, 10
    ANDI r2, 1023
    ST r2, r0, CS_C
    MOV r2, r1
    SHRI r2, 20
    ANDI r2, 15
    ST r2, r0, CS_J
    MOV r2, r1
    SHRI r2, 24
    ANDI r2, 15
    ST r2, r0, CS_I
    SHRI r1, 28
    ST r1, r0, CS_KD
    RET

crp_p:                          ; una regla aprendida (P: entera ; Q: su comienzo)
    LD r1, r0, CR_NC
    ST r1, r0, CP_N0
    LD r6, r0, CS_KD
    ST r6, r0, CP_H
    CALL cp_mapa
    JNZ r1, sal_1
crq_l:
    LD r1, r0, CP_N
    JZ r1, crq_f
    ADDI r1, -1
    ST r1, r0, CP_N
    LD r3, r0, CP_PT
    LD r1, r3, 0
    ADDI r3, 1
    ST r3, r0, CP_PT
    CALL cp_dec
    LD r1, r0, CS_I
    CALL cp_col
    ST r1, r0, CS_I
    LD r1, r0, CS_J
    CALL cp_col
    ST r1, r0, CS_J
    CALL cr_paso
    JZ r1, crq_l
    JMP sal_1
crq_f:                          ; entera: solo su resultado queda sin usar
    LD r1, r0, CP_H
    SEQI r1, KP
    JZ r1, sal_0
    LI r1, 1
    LD r2, r0, CR_NC
    ADDI r2, 15                 ; bits 16 + CP_N0 .. 16 + CR_NC - 2
    SHL r1, r2
    LUI r2, 1
    LD r3, r0, CP_N0
    SHL r2, r3
    SUB r1, r2
    LD r2, r0, CR_FL
    OR r2, r1
    ST r2, r0, CR_FL
    JMP sal_0

; ---- recorrer ---------------------------------------------------------
; generadores: clase | lista de numeros << 4 | corrimientos << 8 | la otra columna << 12
;    listas: 1 comunes (o los aprendidos), 2 de 2 a 127, 3 de 2 a 1023, 4 de 2 a 12, 5 de 1 a 127, 6 el ultimo, 7 parejas de cambio de base, 8 reglas, 9 comienzos
;    corrimientos: 0 uno, 1 (0, k-1), 2 (0, k-1, k/2), 3 todos, 4 las cuatro cuentas, 5 que columnas, 6 dos ; la otra columna: 1 cualquiera, 2 desde i, 3 desde i + 1
CR_G:       .word 0, 0x0010, 0x0110, 0x0210, 0x0310, 0x0020, 0x0220, 0x0230, 0x0320, 0x0060, 0x0160, 0x0360     ; -, Sa0 Say Sax Sac Sb0 Sbx Sdx Sbc S=0 S=y S=c
            .word 0x1601, 0x2402, 0x2003, 0x3604, 0x0345, 0x0045, 0x0006, 0x0057, 0x0078, 0x0068                ; D J M X Z z W N Rp R=
            .word 0x1019, 0x1029, 0x058A, 0x059C                                                                ; La Lb P Q
CR_LFN:     .word 10, 100, 60, 2, 12, 7, 24, 3, 5, 4, 30, 6, 8, 9, 15, 20, 25, 50, 1000, 365, 16, 40, 200, 500  ; numeros comunes
.equ CR_LFC, 24
CR_D3:      .word 100, 10, 1000

cr_sig:                         ; la posicion que sigue en el nivel CR_LV -> r1 = 0: el paso, en CS_* ; 1: no hay mas
    LD r13, r0, CR_LV
    LD r1, r13, CR_LF
    ST r1, r0, CR_FL
    LD r12, r13, CR_LN          ; r12 = columnas que hay
    ST r12, r0, CR_NC
    LD r1, r13, CR_LU
    ST r1, r0, CR_UK
    LD r11, r13, CR_GN          ; r11 = generador
csg_o:                          ; el corrimiento que sigue
    LD r10, r13, CR_PO
    ADDI r10, 1
    ST r10, r13, CR_PO
csg_v:                          ; vale la posicion (r5 = i, r6 = j, r7 = q, r10 = o)?
    LD r5, r13, CR_PI
    LD r6, r13, CR_PJ
    LD r7, r13, CR_PQ
    LI r9, 0
    MOV r1, r11                 ; r8 = el numero (r9 = el otro, si es un cambio de base)
    SHRI r1, 4
    ANDI r1, 15
    LD r1, r1, csg_t
    JR r1
csg_t:      .word csg_l0, csg_la, csg_l2, csg_l2, csg_l2, csg_l1, csg_lu, csg_lp, csg_l0, csg_l0
csg_la:
    LD r1, r0, CR_LA
    ADD r1, r7
    LD r8, r1, 0
    JMP csg_k
csg_l1:
    MOV r8, r7
    ADDI r8, 1
    JMP csg_k
csg_l2:
    MOV r8, r7
    ADDI r8, 2
    JMP csg_k
csg_lu:
    LD r8, r0, CR_UK
    MOV r1, r11
    ANDI r1, 15
    SEQI r1, KR
    JZ r1, csg_k
    LD r8, r0, CR_RK
    LD r9, r0, CR_RC
    JMP csg_k
csg_lp:                         ; (100, 10, 1000) con cada comun ; despues, k con k - 1
    LD r1, r0, CR_NQ+1
    MOV r2, r7
    DIV r2, r1
    MOV r3, r7
    MOD r3, r1
    LD r1, r0, CR_LA
    ADD r1, r3
    LD r9, r1, 0
    MOV r1, r2
    SLTI r1, 3
    JZ r1, csg_lq
    LD r8, r2, CR_D3
    MOV r1, r9
    SLTI r1, 2
    JNZ r1, csg_q
    MOV r1, r8
    SUB r1, r9
    JZ r1, csg_q
    JMP csg_k
csg_lq:
    MOV r8, r9
    ADDI r9, -1
    JMP csg_k
csg_l0:
    MOV r8, r7
csg_k:
    MOV r1, r11                 ; cuantos corrimientos
    SHRI r1, 8
    ANDI r1, 15
    LD r2, r1, csg_n            ; (los fijos)
    JNZ r2, csg_c
    MOV r2, r8
    SEQI r1, 3
    JNZ r1, csg_c               ; todos: k
    MOV r3, lr
    CALL cr_mapas
    MOV lr, r3
csg_c:
    MOV r1, r10
    SLT r1, r2
    JZ r1, csg_q
    MOV r4, r11                 ; r4 = clase ; r3 = otra columna
    ANDI r4, 15
    MOV r3, r11
    SHRI r3, 12
    MOV r1, r4
    SEQI r1, KW
    JNZ r1, csg_w
    MOV r1, r4
    SLTI r1, KP
    JZ r1, csg_p
    LD r1, r0, CR_ARB           ; cada columna, en un solo paso
    JZ r1, csg_1
    LD r1, r0, CR_FL
    SHRI r1, 16
    MOV r2, r1
    SHR r1, r5
    ANDI r1, 1
    JNZ r1, csg_i
    JZ r3, csg_1
    MOV r1, r4
    SEQI r1, KD
    JNZ r1, csg_1
    SHR r2, r6
    ANDI r2, 1
    JNZ r2, csg_j
csg_1:
    MOV r1, r11
    ANDI r1, 0xF0
    JZ r1, csg_2                ; sin numero
    SEQI r1, 0x50
    XORI r1, 1
    MOV r2, r8                  ; 0 o 1 (el 1 vale solo en la lista desde 1): no hay
    SLTI r2, 2
    AND r2, r1
    JNZ r2, csg_q
    MOV r1, r4
    SEQI r1, KL
    JNZ r1, csg_2
    LD r1, r5, CR_MX            ; no puede pasar de la cota de la columna
    SLT r1, r8
    JZ r1, csg_2
    MOV r1, r11
    ANDI r1, 0xF0
    SHRI r1, 4
    ADDI r1, -2
    SLTI r1, 4
    JNZ r1, csg_j               ; (listas que suben: los que siguen tampoco)
    JMP csg_q
csg_2:
    LD r1, r4, csg_u            ; lo propio de cada clase
    JR r1
csg_u:      .word csg_s, csg_d, csg_jj, csg_m, csg_x, csg_a, csg_a, csg_a, csg_r, csg_d
csg_d:                          ; i div j ; i * k + j: con otra columna
    MOV r1, r5
    SUB r1, r6
    JZ r1, csg_j
csg_a:
    MOV r9, r10
    JMP csg_si
csg_jj:                         ; una columna con ella misma: solo el producto
    MOV r9, r10
    MOV r1, r5
    SUB r1, r6
    JNZ r1, csg_si
    MOV r1, r10
    ADDI r1, -3
    JNZ r1, csg_o
    JMP csg_si
csg_m:                          ; despues de otro producto, solo los que siguen en el orden
    LI r9, 3
    JZ r13, csg_si
    LD r1, r13, CR_GN-1
    SUB r1, r11
    JNZ r1, csg_si
    LD r1, r13, CR_PI-1
    SHLI r1, 4
    LD r2, r13, CR_PJ-1
    ADD r1, r2
    MOV r2, r5
    SHLI r2, 4
    ADD r2, r6
    SLT r1, r2
    JZ r1, csg_j
    JMP csg_si
csg_x:
    MOV r9, r10
    ADDI r9, 4
    JMP csg_si
csg_r:                          ; el mismo cambio de base que el paso anterior: en las entradas que siguen
    MOV r1, r11
    ANDI r1, 0xF0
    SEQI r1, 0x60
    JZ r1, csg_si
    LD r1, r13, CR_PI-1
    SLT r1, r5
    JZ r1, csg_i
    LD r1, r0, CR_NI
    MOV r2, r5
    SLT r2, r1
    JZ r2, csg_no
    JMP csg_si
csg_p:                          ; regla aprendida ; el comienzo: 2 pasos o mas, y no toda
    MOV r9, r10
    SEQI r4, KQ
    JZ r4, csg_si
    MOV r1, r8
    ANDI r1, 7
    MOV r2, r1
    SLTI r2, 2
    JNZ r2, csg_q
    MOV r2, r8
    SHRI r2, 3
    LD r2, r2, LB_P
    LD r2, r2, 0
    SHRI r2, 12
    SLT r1, r2
    JZ r1, csg_q
    JMP csg_si
csg_w:                          ; (la columna 0/1 es la ultima)
    MOV r5, r12
    ADDI r5, -1
    ST r5, r13, CR_PI
    MOV r9, r10
    JMP csg_si
csg_s:                          ; el corrimiento: 0, k - 1, k / 2, o todos
    MOV r9, r10
    MOV r1, r11
    SHRI r1, 8
    ANDI r1, 15
    SEQI r1, 3
    OR r1, r10
    SEQI r1, 0
    JNZ r1, csg_si              ; (o = 0)
    MOV r1, r11
    SHRI r1, 8
    ANDI r1, 15
    SEQI r1, 3
    JNZ r1, csg_si
    MOV r9, r8
    ADDI r9, -1
    MOV r1, r10
    SEQI r1, 1
    JNZ r1, csg_si
    MOV r9, r8
    SHRI r9, 1
    MOV r1, r8
    SEQI r1, 2
    JNZ r1, csg_o               ; (con 2, k / 2 es k - 1)
csg_si:
    MOV r1, r11
    ANDI r1, 15
    ST r1, r0, CS_KD
    ST r5, r0, CS_I
    ST r6, r0, CS_J
    ST r8, r0, CS_K
    ST r9, r0, CS_C
    ST r8, r13, CR_TK
    ST r9, r13, CR_TC
    LI r1, 0
    RET
csg_q:                          ; el numero que sigue
    ST r0, r13, CR_PO
    LI r10, 0
    LD r7, r13, CR_PQ
    ADDI r7, 1
    ST r7, r13, CR_PQ
    MOV r1, r11
    SHRI r1, 4
    ANDI r1, 15
    LD r1, r1, CR_NQ
    SLT r7, r1
    JNZ r7, csg_v
csg_j:                          ; la otra columna
    ST r0, r13, CR_PO
    ST r0, r13, CR_PQ
    LI r10, 0
    MOV r1, r11
    SHRI r1, 12
    JZ r1, csg_i
    LD r1, r13, CR_PJ
    ADDI r1, 1
    ST r1, r13, CR_PJ
    SLT r1, r12
    JNZ r1, csg_v
csg_i:                          ; la columna que sigue
    MOV r1, r11
    ANDI r1, 15
    MOV r2, r1
    SEQI r2, KW
    SLTI r1, KP
    XORI r1, 1
    OR r1, r2
    JNZ r1, csg_no              ; (la 0/1 y las reglas no eligen columna)
    ST r0, r13, CR_PO
    ST r0, r13, CR_PQ
    LI r10, 0
    LD r1, r13, CR_PI
    ADDI r1, 1
    ST r1, r13, CR_PI
    MOV r2, r1
    SLT r2, r12
    JZ r2, csg_no
    MOV r2, r11
    SHRI r2, 12
    SLTI r2, 2                  ; (0 y 1: j desde 0)
    JZ r2, csg_i2
    LI r1, 0
csg_i2:
    MOV r2, r11
    SHRI r2, 12
    SEQI r2, 3
    ADD r1, r2
    ST r1, r13, CR_PJ
    SLT r1, r12
    JNZ r1, csg_v
csg_no:
    LI r1, 1
    RET
csg_n:      .word 1, 2, 3, 0, 4, 0, 2

cr_mapas:                       ; r8 = regla (o comienzo, en r11 KQ) -> r2 = de cuantas maneras se eligen sus columnas entre r12 (incluye las repetidas)
    MOV r1, r11
    ANDI r1, 15
    SEQI r1, KQ
    MOV r2, r8
    JZ r1, cmp_1
    SHRI r2, 3
cmp_1:
    LD r1, r2, LB_P
    LD r1, r1, 0
    SHRI r1, 8
    ANDI r1, 3
    LI r2, 1
cmp_2:
    MUL r2, r12
    ADDI r1, -1
    JNZ r1, cmp_2
    RET

cr_nivel:                       ; entra al nivel CR_LV: anota las columnas, las marcas y el ultimo numero ; la posicion, antes de la primera
    LD r1, r0, CR_LV
    LD r2, r0, CR_NC
    ST r2, r1, CR_LN
    LD r2, r0, CR_FL
    ST r2, r1, CR_LF
    LD r2, r0, CR_UK
    ST r2, r1, CR_LU
    LD r2, r0, CR_SEG           ; (si se sigue de otro dia, la posicion ya esta)
    JNZ r2, crn_x
    ST r0, r1, CR_PI
    ST r0, r1, CR_PQ
    LI r2, 0
    ADDI r2, -1
    ST r2, r1, CR_PO
    LD r2, r1, CR_GN
    SHRI r2, 12
    SEQI r2, 3
    ST r2, r1, CR_PJ
crn_x:
    RET

cr_esq:                         ; r1 = esqueleto -> r1 = 0 si lo recorrio entero, 1 si se corto (CR_TOP) ; con CR_SEG = 1 + nivel sigue desde las posiciones que hay
    PUSH lr
    MOV r2, r1
    SHRI r2, 30
    ANDI r2, 1
    ST r2, r0, CR_ARB
    SHLI r1, 2                  ; (sin las dos marcas: con 6 pasos la 30 quedaria como un paso mas)
    SHRI r1, 2
    LI r3, 0
ces_g:
    MOV r2, r1
    ANDI r2, 31
    JZ r2, ces_0
    LD r2, r2, CR_G
    ST r2, r3, CR_GN
    ADDI r3, 1
    SHRI r1, 5
    JMP ces_g
ces_0:
    ST r3, r0, CR_LEN
    LD r1, r0, CR_NI
    ST r1, r0, CR_NC
    ST r0, r0, CR_FL
    ST r0, r0, CR_UK
    ST r0, r0, CR_LV
    JZ r3, ces_v                ; sin pasos: las entradas solas
    CALL cr_nivel
    LD r1, r0, CR_SEG
    JZ r1, ces_l
ces_r:                          ; rehace los niveles de afuera
    LD r1, r0, CR_SEG
    ADDI r1, -1
    ST r1, r0, CR_SEG
    JZ r1, ces_l
    LD r2, r0, CR_LV
    LD r1, r2, CR_PO
    ADDI r1, -1
    ST r1, r2, CR_PO
    CALL cr_sig
    JNZ r1, ces_n               ; (no deberia pasar: la lista cambio)
    CALL cr_paso
    JNZ r1, ces_n
    LD r1, r0, CR_LV
    ADDI r1, 1
    ST r1, r0, CR_LV
    CALL cr_nivel
    JMP ces_r
ces_n:
    ST r0, r0, CR_SEG
ces_l:
    LD r1, r0, CLOCK
    LD r2, r0, CR_TOP
    SLT r1, r2
    JZ r1, sal_1
    CALL cr_sig
    JNZ r1, ces_b
    CALL cr_paso
    JNZ r1, ces_l
    LD r1, r0, CR_LV
    ADDI r1, 1
    LD r2, r0, CR_LEN
    SUB r2, r1
    JZ r2, ces_c
    ST r1, r0, CR_LV
    CALL cr_nivel
    JMP ces_l
ces_c:
    CALL cr_criba
    JMP ces_l
ces_b:                          ; no hay mas en este nivel
    LD r1, r0, CR_LV
    JZ r1, sal_x
    ADDI r1, -1
    ST r1, r0, CR_LV
    JMP ces_l
ces_v:
    CALL cr_criba
    JMP sal_0

; ---- la cuenta ----------------------------------------------------------
cr_elim:                        ; sin los ejemplos CR_H1 y CR_H2: la salida es una suma de las CR_M columnas CR_PT (mas una constante)? -> r1 = 0 si ; CR_NB = rango
    LI r9, 0                    ; r9 = el primer ejemplo que se ve
    JMP cel_1a
cel_0:
    ADDI r9, 1
cel_1a:
    LD r1, r0, CR_H1
    SUB r1, r9
    JZ r1, cel_0
    LD r1, r0, CR_H2
    SUB r1, r9
    JZ r1, cel_0
    LD r6, r0, CR_M
    ADDI r6, 1                  ; r6 = columnas, con la salida
    MOV r7, r6
cel_1:
    LD r1, r7, CR_PT-1
    ADD r1, r9
    LD r1, r1, 0
    ST r1, r7, CR_W0-1
    ADDI r7, -1
    JNZ r7, cel_1
    LI r10, 0                   ; r10 = filas de la base
    LIW r5, 0x7FF88000          ; (65521 * 32768: para que la resta no de negativa)
cel_e:
    ADDI r9, 1
    LD r1, r0, CR_K
    SUB r1, r9
    JZ r1, cel_f
    LD r1, r0, CR_H1
    SUB r1, r9
    JZ r1, cel_e
    LD r1, r0, CR_H2
    SUB r1, r9
    JZ r1, cel_e
    MOV r7, r6
cel_w:
    LD r1, r7, CR_PT-1
    ADD r1, r9
    LD r1, r1, 0
    LD r2, r7, CR_W0-1
    SUB r1, r2
    ADD r1, r5
    MODI r1, CR_PR
    ST r1, r7, CR_W-1
    ADDI r7, -1
    JNZ r7, cel_w
    LI r8, 0
cel_b:                          ; se le resta cada fila de la base
    MOV r1, r8
    SUB r1, r10
    JZ r1, cel_p
    LD r3, r8, CR_PV
    LD r12, r3, CR_W
    MOV r11, r8
    SHLI r11, 3
    ADDI r11, CR_B
    ADDI r8, 1
    JZ r12, cel_b
    ADD r3, r11
    LD r13, r3, 0
    LI r1, CR_PR
    SUB r1, r12
    MOV r12, r1
    ADD r11, r6
    MOV r7, r6
cel_c:
    ADDI r11, -1
    LD r1, r7, CR_W-1
    MUL r1, r13
    MODI r1, CR_PR
    LD r2, r11, 0
    MUL r2, r12
    ADD r1, r2
    MODI r1, CR_PR
    ST r1, r7, CR_W-1
    ADDI r7, -1
    JNZ r7, cel_c
    JMP cel_b
cel_p:                          ; que quedo?
    LI r7, 0
    MOV r2, r6
cel_q:
    LD r1, r7, CR_W
    ADDI r7, 1
    ADDI r2, -1
    JZ r2, cel_y
    JZ r1, cel_q
    ADDI r7, -1                 ; una fila mas para la base
    ST r7, r10, CR_PV
    MOV r11, r10
    SHLI r11, 3
    ADDI r11, CR_B
    ADDI r10, 1
    MOV r7, r6
cel_g:
    ADDI r7, -1
    LD r1, r7, CR_W
    MOV r2, r11
    ADD r2, r7
    ST r1, r2, 0
    JNZ r7, cel_g
    JMP cel_e
cel_y:                          ; todo 0 menos, quiza, la salida
    JZ r1, cel_e
cel_f:
    ST r10, r0, CR_NB
    RET

cr_inv:                         ; r1 -> r1 = su inverso modulo 65521 (r1 ^ 65519) ; usa r2 .. r5
    MOV r2, r1
    LUI r3, 0xFFEF              ; (el exponente, desde el bit mas alto)
    LI r1, 1
    LI r5, 16
civ_l:
    MUL r1, r1
    MODI r1, CR_PR
    MOV r4, r3
    SHRI r4, 31
    SHLI r3, 1
    JZ r4, civ_n
    MUL r1, r2
    MODI r1, CR_PR
civ_n:
    ADDI r5, -1
    JNZ r5, civ_l
    RET

cr_res:                         ; (despues de cr_elim) los multiplicadores CR_MU y la constante CR_KT -> r1 = 0 si dan todas las salidas
    PUSH lr
    LD r6, r0, CR_M
    MOV r7, r6
crs_z:
    ADDI r7, -1
    ST r0, r7, CR_MU
    JNZ r7, crs_z
    LD r8, r0, CR_NB
crs_b:                          ; de la ultima fila a la primera
    JZ r8, crs_k
    ADDI r8, -1
    MOV r9, r8
    SHLI r9, 3
    ADDI r9, CR_B
    LD r10, r8, CR_PV
    MOV r1, r9
    ADD r1, r6
    LD r11, r1, 0               ; r11 = la salida
    MOV r7, r6
crs_c:
    ADDI r7, -1
    MOV r1, r7
    SUB r1, r10
    JZ r1, crs_d
    MOV r1, r9
    ADD r1, r7
    LD r2, r1, 0
    LI r1, CR_PR
    SUB r1, r2
    LD r2, r7, CR_MU
    MUL r1, r2
    ADD r11, r1
    MODI r11, CR_PR
crs_d:
    JNZ r7, crs_c
    ADD r9, r10
    LD r1, r9, 0
    CALL cr_inv
    MUL r1, r11
    MODI r1, CR_PR
    ST r1, r10, CR_MU
    JMP crs_b
crs_k:                          ; con signo ; y la constante sale del primer ejemplo
    LD r2, r6, CR_PT
    LD r11, r2, 0
    MOV r7, r6
crs_s:
    ADDI r7, -1
    LD r1, r7, CR_MU
    MOV r2, r1
    SLTI r2, 32761
    JNZ r2, crs_t
    LI r2, CR_PR
    SUB r1, r2
    ST r1, r7, CR_MU
crs_t:
    LD r2, r7, CR_PT
    LD r2, r2, 0
    MUL r1, r2
    SUB r11, r1
    JNZ r7, crs_s
    ST r11, r0, CR_KT
    LI r1, 65535
    ADD r1, r11
    LIW r2, 131071
    SLT r1, r2
    JZ r1, sal_1
    LD r9, r0, CR_K
crs_e:                          ; todos los ejemplos, exactos
    ADDI r9, -1
    LD r2, r0, CR_KT
    MOV r7, r6
crs_f:
    ADDI r7, -1
    LD r1, r7, CR_PT
    ADD r1, r9
    LD r1, r1, 0
    LD r3, r7, CR_MU
    MUL r1, r3
    ADD r2, r1
    JNZ r7, crs_f
    LD r1, r6, CR_PT
    ADD r1, r9
    LD r1, r1, 0
    SUB r1, r2
    JNZ r1, sal_x
    JNZ r9, crs_e
    JMP sal_x                   ; (r1 = 0)

cr_criba:                       ; las columnas que hay: la salida es una suma de las que entran en la cuenta? si es una regla que vale, la anota
    PUSH lr
    LD r1, r0, CT_MO            ; tk64: con ejemplos tapados
    SLTI r1, 3
    JZ r1, ct_mitad
    CALL cr_crit
    JNZ r1, sal_x
    CALL ct_cola
    JNZ r1, sal_x
    CALL cr_anota
    POP lr
    RET
cr_junta:                       ; las que entran en la cuenta (CR_PT, CR_ID), de la ultima a la primera -> r3 = cuantas ; r1 = 0 si no son mas de 7
    LD r1, r0, CF_ON            ; tk67
    JNZ r1, cf_junta
    LD r1, r0, CR_FL
    LD r2, r0, CR_NC
    LI r3, 0
    MOV r4, r2
    MULI r4, 48
    ADDI r4, CR_V
crb_l:                          ; de la ultima a la primera
    ADDI r2, -1
    ADDI r4, -48
    MOV r5, r1
    SHR r5, r2
    ANDI r5, 1
    JNZ r5, crb_n
    ST r4, r3, CR_PT
    ST r2, r3, CR_ID
    ADDI r3, 1
    MOV r5, r3
    SEQI r5, 8
    JNZ r5, crb_7
crb_n:
    JNZ r2, crb_l
    LI r1, 0
    RET
crb_7:
    LI r1, 1
    RET
cr_crit:                        ; vale, con los CR_K primeros ejemplos? -> r1 = 0 ; la regla, en CR_AC
    PUSH lr
    CALL cr_junta
    JNZ r1, sal_x
    CALL crb_y
    JNZ r1, sal_x
    LI r1, 255
    ST r1, r0, CR_H1
    ST r1, r0, CR_H2
    CALL cr_elim
    JNZ r1, sal_x
    CALL cr_res
    JNZ r1, sal_x
    LD r2, r0, CR_M             ; las que tienen multiplicador 0 se sacan
    LI r3, 0
    LI r4, 0
crb_z:
    LD r1, r3, CR_MU
    JZ r1, crb_0
    LD r1, r3, CR_PT
    ST r1, r4, CR_PT
    LD r1, r3, CR_ID
    ST r1, r4, CR_ID
    ADDI r4, 1
crb_0:
    ADDI r3, 1
    MOV r1, r3
    SUB r1, r2
    JNZ r1, crb_z
    JZ r4, sal_1                ; (una constante)
    MOV r3, r4
    CALL crb_y
    JNZ r1, sal_x
    CALL cr_elim
    JNZ r1, sal_x
    LD r1, r0, CR_NB
    LD r2, r0, CR_M
    SUB r1, r2
    JNZ r1, sal_x
    CALL cr_res
    JNZ r1, sal_x
    CALL cr_usado               ; ningun paso de mas
    JNZ r1, sal_x
    CALL cr_punt                ; mas corta que lo que explica
    JNZ r1, sal_x
    CALL cr_exp                 ; la regla, escrita en pasos ; entra?
    JNZ r1, sal_x
    ST r0, r0, CR_H1
crb_h:                          ; se esconden de a dos: las columnas tienen que alcanzar igual
    LD r1, r0, CR_H1
    ST r1, r0, CR_H2
crb_i:
    CALL cr_elim
    LD r1, r0, CR_NB
    LD r2, r0, CR_M
    SUB r1, r2
    JNZ r1, sal_x
    LD r1, r0, CF_ON            ; (tk67: con una forma conocida, de a uno)
    JNZ r1, crb_j
    LD r1, r0, CR_H2
    ADDI r1, -1
    ST r1, r0, CR_H2
    SHRI r1, 31
    JZ r1, crb_i
crb_j:
    LD r1, r0, CR_H1
    ADDI r1, 1
    ST r1, r0, CR_H1
    LD r2, r0, CR_K
    SUB r1, r2
    JNZ r1, crb_h
    POP lr
    RET
crb_y:                          ; r3 = columnas en la cuenta ; la salida va despues -> r1 = 0 si los ejemplos alcanzan (sobran 2 o mas)
    ST r3, r0, CR_M
    LI r1, CR_Y
    ST r1, r3, CR_PT
    LD r1, r0, CR_K
    ADDI r1, -3
    LD r2, r0, CF_ON            ; (tk67: con una forma conocida, sobra 1)
    ADD r1, r2
    SLT r1, r3
    RET

; ---- vale? ----------------------------------------------------------------
cr_usado:                       ; -> r1 = 0 si lo que hace cada paso lo usa otro o la suma final
    LI r5, 0                    ; r5 = columnas que hacen falta
    LD r6, r0, CR_M
cru_m:
    ADDI r6, -1
    LD r2, r6, CR_ID
    LI r1, 1
    SHL r1, r2
    OR r5, r1
    JNZ r6, cru_m
    LD r7, r0, CR_LEN
    LD r8, r0, CR_NC            ; r8 = columnas despues del paso
cru_l:
    JZ r7, cru_0
    ADDI r7, -1
    LD r9, r7, CR_LN            ; r9 = columnas antes
    LI r1, 1
    SHL r1, r8
    LI r2, 1
    SHL r2, r9
    SUB r1, r2
    AND r1, r5
    JZ r1, cru_1
    LD r2, r7, CR_GN            ; las que lee
    MOV r3, r2
    ANDI r3, 15
    MOV r1, r3
    SLTI r1, KP
    JZ r1, cru_p
    SEQI r3, KW
    JNZ r3, cru_w
    LD r3, r7, CR_PI
    LI r1, 1
    SHL r1, r3
    OR r5, r1
    SHRI r2, 12
    JZ r2, cru_n
    LD r3, r7, CR_PJ
    LI r1, 1
    SHL r1, r3
    OR r5, r1
    JMP cru_n
cru_w:                          ; (todas)
    LI r1, 1
    SHL r1, r9
    ADDI r1, -1
    OR r5, r1
    JMP cru_n
cru_p:
    MOV r11, r2
    MOV r12, r9
    LD r8, r7, CR_TK
    MOV r4, lr
    CALL cr_mapas               ; r2 = maneras: r12 ^ entradas
    MOV lr, r4
    LD r3, r7, CR_TC
cru_q:
    MOV r1, r2
    SEQI r1, 1
    JNZ r1, cru_n
    DIV r2, r9
    MOV r1, r3
    MOD r1, r9
    DIV r3, r9
    LI r4, 1
    SHL r4, r1
    OR r5, r4
    JMP cru_q
cru_n:
    MOV r8, r9
    JMP cru_l
cru_0:
    LI r1, 0
    RET
cru_1:
    LI r1, 1
    RET

cr_bits:                        ; r1 -> r1 = cuantos bits tiene (0: 0) ; usa r2
    MOV r2, r1
    LI r1, 0
cbi_l:
    JZ r2, cbi_f
    SHRI r2, 1
    ADDI r1, 1
    JMP cbi_l
cbi_f:
    RET

cr_lg4:                         ; r1 -> r1 = 4 * log2, aproximado ; usa r2, r3
    PUSH lr
    MOV r3, r1
    CALL cr_bits
    JZ r1, sal_x
    ADDI r1, -1
    MOV r2, r1                  ; los dos bits que siguen al primero
    SHLI r3, 2
    SHR r3, r2
    ANDI r3, 3
    SHLI r1, 2
    ADD r1, r3
    POP lr
    RET

cr_num:                         ; r1 = numero -> r1 = lo que cuesta: 1 si ya aparecio en la regla, 2 si es de lo aprendido, 2 a 6 si es comun ; usa r2 .. r5
    PUSH lr
    MOV r4, r1
    LD r2, r0, CR_NVI
crn_v:
    JZ r2, crn_n
    ADDI r2, -1
    LD r3, r2, CR_VI
    SUB r3, r4
    JNZ r3, crn_v
    JMP sal_1
crn_n:
    LD r2, r0, CR_NVI
    MOV r1, r2
    SLTI r1, 12
    ADD r1, r2
    ST r1, r0, CR_NVI
    ST r4, r2, CR_VI            ; (si no entra mas, se pisa la que sigue: CR_AC, que se escribe despues)
    LD r2, r0, LB_NN
crn_a:
    JZ r2, crn_c
    ADDI r2, -1
    LD r3, r2, LB_NU
    SUB r3, r4
    JNZ r3, crn_a
    LI r1, 2
    JMP sal_x
crn_c:
    LI r2, 0
crn_d:
    LD r3, r2, CR_LFN
    ADDI r2, 1
    SUB r3, r4
    JZ r3, crn_e
    MOV r1, r2
    SEQI r1, CR_LFC
    JZ r1, crn_d
    MOV r1, r4
    CALL cr_bits
    ADDI r1, 3
    JMP sal_x
crn_e:
    MOV r1, r2
    CALL cr_bits
    ADDI r1, 1
    JMP sal_x

cr_punt:                        ; el puntaje CR_PP: cuanto cuesta decir la regla (en bits) -> r1 = 0 si vale
    PUSH lr
    LD r1, r0, CF_ON            ; tk67
    JNZ r1, cf_punt
    ST r0, r0, CR_NVI
    ST r0, r0, CR_PP
    ST r0, r0, CP_H
cpu_l:                          ; los pasos
    LD r7, r0, CP_H
    LD r1, r0, CR_LEN
    SUB r1, r7
    JZ r1, cpu_f
    LD r9, r7, CR_LN            ; r8 = lo que cuesta elegir una columna (entre las que no se usaron, si cada una se usa una vez)
    LD r1, r0, CR_ARB
    JZ r1, cpu_0
    LD r2, r7, CR_LF
    SHRI r2, 16
    MOV r3, r9
cpu_u:
    ADDI r3, -1
    MOV r1, r2
    SHR r1, r3
    ANDI r1, 1
    SUB r9, r1
    JNZ r3, cpu_u
cpu_0:
    MOV r1, r9
    ADDI r1, -1
    CALL cr_bits
    MOV r8, r1
    ADDI r1, 2
    CALL cpu_mas
    LD r11, r7, CR_GN
    MOV r1, r11
    ANDI r1, 15
    LD r9, r7, CR_TK
    LD r10, r7, CR_TC
    LD r1, r1, cpu_t
    JR r1
cpu_t:      .word cpu_s, cpu_d, cpu_j, cpu_j, cpu_j, cpu_z, cpu_w, cpu_k, cpu_r, cpu_q, cpu_p, cpu_n, cpu_p
cpu_mas:                        ; CR_PP += r1 ; r1 = 1, r2: usados
    LD r2, r0, CR_PP
    ADD r2, r1
    ST r2, r0, CR_PP
    RET
cpu_s:                          ; partir: el numero, y el corrimiento: 0, k - 1 (1), k / 2 (2), otro
    MOV r1, r9
    CALL cr_num
    CALL cpu_mas
    JZ r10, cpu_n
    LI r1, 1
    MOV r2, r9
    SUB r2, r10
    SEQI r2, 1
    JNZ r2, cpu_a
    LI r1, 2
    MOV r2, r9
    SHRI r2, 1
    SUB r2, r10
    JZ r2, cpu_a
    MOV r1, r9
    CALL cr_bits
    ADDI r1, 3
    JMP cpu_a
cpu_d:                          ; dividir: la otra columna ; 1 mas para arriba
    MOV r1, r8
    ADD r1, r10
    JMP cpu_a
cpu_j:                          ; juntar: la otra columna y la operacion
    MOV r1, r8
    ADDI r1, 1
    JMP cpu_a
cpu_z:                          ; multiplo: el numero, y el resto si no es 0
    MOV r1, r9
    CALL cr_bits
    JZ r10, cpu_a
    SHLI r1, 1
    JMP cpu_a
cpu_r:                          ; cambio de base: los dos numeros
    MOV r1, r10
    CALL cr_num
    CALL cpu_mas
    JMP cpu_k
cpu_q:
    MOV r1, r8
    CALL cpu_mas
cpu_k:
    MOV r1, r9
    CALL cr_num
cpu_a:
    CALL cpu_mas
cpu_n:
    LD r7, r0, CP_H
    ADDI r7, 1
    ST r7, r0, CP_H
    JMP cpu_l
cpu_w:
    LI r1, 2
    JMP cpu_a
cpu_p:                          ; aprendida: cual (y el corte), y una columna por cada entrada (la primera ya se conto)
    LD r1, r0, LB_N
    CALL cr_bits
    CALL cpu_mas
    LD r13, r7, CR_TK
    ANDI r11, 15
    SEQI r11, KQ
    JNZ r11, cpu_p2
    LD r12, r13, LB_F           ; entera: los multiplicadores de su suma ya no son numeros nuevos
    LD r6, r12, -1
    ANDI r6, 1023
cpu_p1:
    LD r1, r12, 0
    ADDI r12, 1
    SHLI r1, 5
    SHRI r1, 5
    CALL cr_num
    ADDI r6, -1
    JNZ r6, cpu_p1
    JMP cpu_p3
cpu_p2:
    SHRI r13, 3
cpu_p3:
    LD r1, r13, LB_P
    LD r1, r1, 0
    SHRI r1, 8
    ANDI r1, 3
    ADDI r1, -1
    MUL r1, r8
    SHLI r11, 1                 ; (2 mas por el corte)
    ADD r1, r11
    JMP cpu_a
cpu_f:                          ; la suma final: 2 por columna, y los numeros
    LD r1, r0, CR_PP
    ST r1, r0, CR_PS
    LD r7, r0, CR_M
cpu_m:
    ADDI r7, -1
    LI r1, 2
    CALL cpu_mas
    LD r1, r7, CR_MU
    CALL cr_abs
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, cpu_m1
    CALL cr_num
    CALL cpu_mas
cpu_m1:
    JNZ r7, cpu_m
    LD r1, r0, CR_KT
    JZ r1, cpu_e
    CALL cr_abs
    CALL cr_bits
    ADDI r1, 2
    CALL cpu_mas
cpu_e:
    CALL ct_corto               ; tk64
    JNZ r1, sal_x
cpu_x:                          ; las columnas nuevas tienen que explicar mas de lo que cuesta armarlas
    LD r7, r0, CR_M
    LI r8, 0
    LI r9, 0
cpx_l:
    ADDI r7, -1
    LD r1, r7, CR_ID
    LD r2, r0, CR_NI
    SLT r1, r2
    JNZ r1, cpx_n
    LI r9, 1
    LD r10, r7, CR_PT
    CALL cr_h4
    LD r2, r0, CR_K
    MUL r1, r2
    ADD r8, r1
cpx_n:
    JNZ r7, cpx_l
    JZ r9, sal_0
    LD r1, r0, CR_PS
    SHLI r1, 2
    ADDI r1, -16
    MOV r2, r1
    SHRI r2, 31
    JNZ r2, sal_0
    MOV r2, r8
    SLT r2, r1
    MOV r1, r2
    POP lr
    RET

cr_abs:                         ; r1 con signo -> r1 = su valor absoluto, r2 = 1 si era negativo
    MOV r2, r1
    SHRI r2, 31
    JZ r2, cab_f
    LI r3, 0
    SUB r3, r1
    MOV r1, r3
cab_f:
    RET

cr_h4:                          ; r10 = direccion de una columna -> r1 = 4 * log2 de cuantos valores distintos parece tener (por las parejas iguales) ; usa r2 .. r6
    LD r5, r0, CR_K
    LI r4, 0                    ; r4 = parejas iguales
chh_e:
    ADDI r5, -1
    JZ r5, chh_f
    MOV r1, r10
    ADD r1, r5
    LD r2, r1, 0
    MOV r6, r5
chh_l:
    ADDI r1, -1
    LD r3, r1, 0
    SUB r3, r2
    SEQI r3, 0
    ADD r4, r3
    ADDI r6, -1
    JNZ r6, chh_l
    JMP chh_e
chh_f:
    JNZ r4, cr_h4c
    LI r4, 1
cr_h4c:                         ; r4 = parejas iguales (1 o mas)
    PUSH lr
    LD r1, r0, CR_K
    MOV r2, r1
    ADDI r2, -1
    MUL r1, r2
    SHLI r1, 3
    DIV r1, r4
    CALL cr_lg4
    ADDI r1, -16
    POP lr
    RET

; ---- la regla, escrita en pasos ----------------------------------------------
;  [largo | entradas << 8 | pasos << 12], y cada paso: clase << 28 | i << 24 | j << 20 | c << 10 | k.  La suma final es el ultimo paso (KF): k = cuantas
;  columnas ; siguen los multiplicadores (columna << 28 | signo << 27 | valor) y la constante.
cr_exp:                         ; la que se mira, en CR_AC (las aprendidas que use, desplegadas) ; y prueba si entra en la maquina -> r1 = 0
    PUSH lr
    LI r13, CR_AC+1             ; r13 = donde va
    LI r12, 0                   ; r12 = pasos
    LI r7, 0                    ; r7 = nivel
cex_l:
    LD r1, r0, CR_LEN
    SUB r1, r7
    JZ r1, cex_f
    LD r5, r7, CR_GN
    ANDI r5, 15                 ; r5 = clase
    LD r9, r7, CR_LN
    LD r8, r7, CR_TK
    LD r10, r7, CR_TC
    MOV r1, r5
    SLTI r1, KP
    JZ r1, cex_p
    MOV r1, r5
    SEQI r1, KW
    JNZ r1, cex_w
    LD r3, r7, CR_PI
    LD r4, r7, CR_PJ
    CALL cex_1
    JNZ r1, sal_x
cex_n:
    ADDI r7, 1
    JMP cex_l
cex_1:                          ; un paso mas: r5 clase, r3 i, r4 j, r8 k, r10 c -> r1 = 0 si hay lugar
    MOV r1, r5
    SHLI r1, 4
    OR r1, r3
    SHLI r1, 4
    OR r1, r4
    SHLI r1, 10
    OR r1, r10
    SHLI r1, 10
    OR r1, r8
    ADDI r12, 1
cex_2:                          ; r1 = una palabra mas
    ST r1, r13, 0
    ADDI r13, 1
    LI r1, CR_AC+31
    SLT r1, r13
    RET
cex_w:                          ; la 0/1 por cada una: productos
    LI r4, 0
    LI r5, KM
    LI r8, 0
    LI r10, 3
cex_w1:
    LD r1, r7, CR_LF
    SHR r1, r4
    ANDI r1, 1
    JNZ r1, cex_w2
    MOV r3, r9
    ADDI r3, -1
    MOV r1, r3
    SUB r1, r4
    JZ r1, cex_w2
    CALL cex_1
    JNZ r1, sal_x
cex_w2:
    ADDI r4, 1
    MOV r1, r4
    SUB r1, r9
    JNZ r1, cex_w1
    JMP cex_n
cex_p:                          ; aprendida: sus pasos, con las columnas de aca
    ST r9, r0, CP_N0
    PUSH r7
    LD r1, r7, CR_LF
    ST r1, r0, CR_FL
    MOV r6, r5
    MOV r7, r8
    MOV r8, r10
    CALL cp_mapa
    POP r7
    JNZ r1, sal_1
    LD r11, r0, CP_PT
cex_q:
    LD r1, r0, CP_N
    JZ r1, cex_n
    ADDI r1, -1
    ST r1, r0, CP_N
    LD r1, r11, 0
    ADDI r11, 1
    CALL cp_dec
    LD r5, r0, CS_KD
    LD r8, r0, CS_K
    LD r10, r0, CS_C
    LD r1, r0, CS_J
    CALL cp_col
    MOV r4, r1
    LD r1, r0, CS_I
    CALL cp_col
    MOV r3, r1
    CALL cex_1
    JNZ r1, sal_x
    SEQI r5, KF
    JZ r5, cex_q
cex_q1:                         ; su suma: los multiplicadores cambian de columna ; la constante, igual
    JZ r8, cex_q2
    ADDI r8, -1
    LD r1, r11, 0
    ADDI r11, 1
    MOV r6, r1
    SHLI r6, 4
    SHRI r6, 4
    SHRI r1, 28
    CALL cp_col
    SHLI r1, 28
    OR r1, r6
    CALL cex_2
    JNZ r1, sal_x
    JMP cex_q1
cex_q2:
    LD r1, r11, 0
    ADDI r11, 1
    CALL cex_2
    JNZ r1, sal_x
    JMP cex_q
cex_f:                          ; la suma final
    LI r5, KF
    LI r3, 0
    LI r4, 0
    LI r10, 0
    LD r8, r0, CR_M
    CALL cex_1
    JNZ r1, sal_x
    LD r6, r0, CR_M             ; (de la columna mas vieja a la mas nueva)
cex_m:
    ADDI r6, -1
    LD r1, r6, CR_MU
    CALL cr_abs
    SHLI r2, 27
    OR r1, r2
    LD r2, r6, CR_ID
    SHLI r2, 28
    OR r1, r2
    CALL cex_2
    JNZ r1, sal_x
    JNZ r6, cex_m
    LD r1, r0, CR_KT
    CALL cex_2
    JNZ r1, sal_x
    MOV r1, r13                 ; encabezado
    ADDI r1, 0-CR_AC
    LD r2, r0, CR_NI
    SHLI r2, 8
    OR r1, r2
    SHLI r12, 12
    OR r1, r12
    ST r1, r0, CR_AC
    LI r10, CR_AC
    CALL cr_comp
    POP lr
    RET

; ---- de pasos a modulos ----------------------------------------------------
.equ CX_OF,    0x5E20           ; de una regla: donde empieza cada paso ...
.equ CX_CO,    0x5E30           ; ... su primera columna ...
.equ CX_US,    0x5E40           ; ... y por cada columna, el ultimo paso que la usa (255 = ninguno)
.equ CX_CA,    0x5E50           ; canal de cada columna
.equ CX_N,     0x5E60           ; pasos
.equ CX_H,     0x5E61           ; paso en curso
.equ CX_LI,    0x5E62           ; canales libres (bit = canal)
.equ CX_SL,    0x5E63           ; slot
.equ CX_O1,    0x5E64           ; canal de lo que sale (255 = no hace falta)
.equ CX_O2,    0x5E65
.equ CX_I,     0x5E66           ; canales de lo que entra
.equ CX_J,     0x5E67
.equ CX_PT,    0x5E68           ; (suma) multiplicador en curso, cuantos faltan
.equ CX_NT,    0x5E69
.equ CX_PF,    0x5E6A
.equ CX_NC,    0x5E6B           ; (cr_anota)
.equ CX_FL,    0x5E6C
.equ CX_RG,    0x5E6D           ; la regla

cr_vida:                        ; CX_RG = regla -> CX_N, CX_OF, CX_CO, CX_US
    PUSH lr
    LI r1, 255
    LI r2, 16
cvi_z:
    ADDI r2, -1
    ST r1, r2, CX_US
    JNZ r2, cvi_z
    LD r3, r0, CX_RG
    LD r1, r3, 0
    MOV r2, r1
    SHRI r2, 12
    ST r2, r0, CX_N
    SHRI r1, 8
    ANDI r1, 3
    MOV r5, r1                  ; r5 = columna que sigue
    ADDI r3, 1
    LI r4, 0
cvi_l:
    ST r3, r4, CX_OF
    ST r5, r4, CX_CO
    LD r1, r3, 0
    ADDI r3, 1
    ADDI r5, 1
    MOV r2, r1
    SHRI r2, 28
    MOV r6, r2
    SLTI r6, 2                  ; partir y dividir hacen dos
    ADD r5, r6
    SEQI r2, KF
    JZ r2, cvi_n
    ANDI r1, 1023
    ADD r3, r1
    ADDI r3, 1
cvi_n:
    ADDI r4, 1
    LD r1, r0, CX_N
    SUB r1, r4
    JNZ r1, cvi_l
    MOV r7, r4                  ; del ultimo al primero: lo que hace falta
    LI r8, 1
cvi_b:
    ADDI r7, -1
    JNZ r8, cvi_u               ; (el ultimo, siempre)
    CALL cr_vivo
    JZ r1, cvi_s
cvi_u:
    LI r8, 0
    LD r3, r7, CX_OF
    LD r1, r3, 0
    CALL cp_dec
    LD r1, r0, CS_KD
    MOV r2, r1
    SEQI r2, KF
    JNZ r2, cvi_f
    LD r2, r0, CS_I
    CALL cvi_m
    LD r1, r0, CS_KD
    LI r2, 0x21E                ; las clases que leen otra columna: D J M X L
    SHR r2, r1
    ANDI r2, 1
    JZ r2, cvi_s
    LD r2, r0, CS_J
    CALL cvi_m
    JMP cvi_s
cvi_f:
    LD r5, r0, CS_K
cvi_g:
    JZ r5, cvi_s
    ADDI r5, -1
    ADDI r3, 1
    LD r2, r3, 0
    SHRI r2, 28
    CALL cvi_m
    JMP cvi_g
cvi_s:
    JNZ r7, cvi_b
    POP lr
    RET
cvi_m:                          ; la columna r2 se usa en el paso r7 (si no la usa otro despues)
    LD r1, r2, CX_US
    SEQI r1, 255
    JZ r1, cvi_x
    ST r7, r2, CX_US
cvi_x:
    RET

cr_vivo:                        ; r7 = paso -> r1 = 1 si algo de lo que hace se usa ; usa r2, r3
    LD r2, r7, CX_CO
    LD r1, r2, CX_US
    SEQI r1, 255
    XORI r1, 1
    LD r3, r7, CX_OF
    LD r3, r3, 0
    SHRI r3, 28
    SLTI r3, 2
    JZ r3, cvv_f
    LD r2, r2, CX_US+1
    SEQI r2, 255
    XORI r2, 1
    OR r1, r2
cvv_f:
    RET

cr_ld1:                         ; LD r1, canal r4
    LI r2, 1
cr_ld:                          ; LD r(r2), canal r4
    LI r1, OP_LD
    LI r3, 0
    ADDI r4, CH
    JMP emit_i
cr_st:                          ; ST r(r2), canal r4 (255: no hace falta)
    MOV r1, r4
    SEQI r1, 255
    JNZ r1, cvv_f
    LI r1, OP_ST
    LI r3, 0
    ADDI r4, CH
    JMP emit_i
cr_k1:                          ; op r1, CS_K  (r1 = op)
    LI r2, 1
cr_kk:
    LI r3, 0
    LD r4, r0, CS_K
    JMP emit_i
cr_oo:                          ; op r1, r2
    LI r2, 1
    LI r3, 2
    LI r4, 0
    JMP emit_i

cr_cierra:                      ; el modulo armado pasa a la cadena -> r1 = 0
    PUSH lr
    LD r1, r0, PRO_N
    JZ r1, sal_x
    LI r1, OP_RET
    LI r2, 0
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, PRO_W
    LD r2, r0, PRO_N
    CALL verificar
    JNZ r1, sal_x
    LD r2, r0, CX_SL
    MOV r1, r2
    SLTI r1, NSLOT
    JZ r1, sal_1
    MOV r1, r2
    ADDI r1, 1
    ST r1, r0, CX_SL
    CALL td_put5
    ST r0, r0, PRO_N
    JMP sal_0

cr_canal:                       ; r5 = columna -> r1 = un canal libre para ella (255 si nadie la usa) ; 0 si no hay
    LI r1, 255
    LD r2, r5, CX_US
    SEQI r2, 255
    JNZ r2, ccn_f
    LI r1, 0
    LD r2, r0, CX_LI
    JZ r2, ccn_f
ccn_l:
    ADDI r1, 1
    MOV r3, r2
    SHR r3, r1
    ANDI r3, 1
    JZ r3, ccn_l
    LI r3, 1
    SHL r3, r1
    SUB r2, r3
    ST r2, r0, CX_LI
    ST r1, r5, CX_CA
ccn_f:
    RET

cr_libra:                       ; r5 = columna: si este paso (CX_H) es el ultimo que la usa, su canal queda libre (el de a, no: el verificador no deja escribir en c0)
    LD r1, r5, CX_US
    LD r2, r0, CX_H
    SUB r1, r2
    JNZ r1, ccn_f
    LD r1, r5, CX_CA
    JZ r1, ccn_f
    LI r2, 1
    SHL r2, r1
    LD r1, r0, CX_LI
    OR r1, r2
    ST r1, r0, CX_LI
    RET

cr_comp:                        ; r10 = regla: hecha modulos, en la cadena, y probada con los ejemplos -> r1 = 0 si entra y los cumple
    PUSH lr
    ST r10, r0, CX_RG
    CALL cr_vida
    CALL td_limpiar
    ST r0, r0, PRO_N
    ST r0, r0, CX_SL
    ST r0, r0, CX_H
    LD r1, r0, CR_NI
    LI r2, 0x7F                 ; canales libres: los que siguen a las entradas, hasta c6 (c7 es la salida)
    SHR r2, r1
    SHL r2, r1
    ST r2, r0, CX_LI
ccm_e:
    ADDI r1, -1
    ST r1, r1, CX_CA
    JNZ r1, ccm_e
ccm_l:
    LD r7, r0, CX_H
    LD r3, r7, CX_OF
    LD r1, r3, 0
    CALL cp_dec
    LD r7, r0, CX_H
    LD r1, r0, CX_N
    ADDI r1, -1
    SUB r1, r7
    JZ r1, ccm_u                ; la suma final
    CALL cr_vivo
    JZ r1, ccm_n
    LD r1, r0, CS_KD
    MOV r2, r1
    SEQI r2, KF
    JNZ r2, ccm_s
    LD r2, r1, ccm_t            ; entra en este modulo?
    LD r1, r0, PRO_N
    ADD r2, r1
    SLTI r2, 17
    JNZ r2, ccm_1
    CALL cr_cierra
    JNZ r1, sal_x
ccm_1:
    LD r5, r0, CS_I
    LD r1, r5, CX_CA
    ST r1, r0, CX_I
    LD r5, r0, CS_J
    LD r1, r5, CX_CA
    ST r1, r0, CX_J
    LD r1, r0, CS_KD            ; los canales que se liberan (se leen antes de escribir)
    LI r2, 0x21E
    SHR r2, r1
    ANDI r2, 1
    JZ r2, ccm_2
    CALL cr_libra
ccm_2:
    LD r5, r0, CS_I
    CALL cr_libra
    LD r7, r0, CX_H
    LD r5, r7, CX_CO
    CALL cr_canal
    JZ r1, sal_1
    ST r1, r0, CX_O1
    LD r1, r0, CS_KD
    SLTI r1, 2
    JZ r1, ccm_3
    ADDI r5, 1
    CALL cr_canal
    JZ r1, sal_1
    ST r1, r0, CX_O2
ccm_3:
    LD r4, r0, CX_I             ; LD r1, i
    CALL cr_ld1
    LD r1, r0, CS_KD
    LD r1, r1, ccm_j
    CALLR r1
ccm_n:
    LD r7, r0, CX_H
    ADDI r7, 1
    ST r7, r0, CX_H
    JMP ccm_l
ccm_s:                          ; una suma adentro: primero su canal (puede ir en dos modulos)
    LD r5, r7, CX_CO
    CALL cr_canal
    JZ r1, sal_1
    ST r1, r0, CX_O1
    CALL cr_suma
    JNZ r1, sal_x
    LD r7, r0, CX_H             ; y despues se liberan los que uso
    LD r3, r7, CX_OF
    LD r1, r3, 0
    ANDI r1, 1023
    ST r1, r0, CX_NT
    ST r3, r0, CX_PT
ccm_f:
    LD r1, r0, CX_NT
    JZ r1, ccm_n
    ADDI r1, -1
    ST r1, r0, CX_NT
    LD r3, r0, CX_PT
    ADDI r3, 1
    ST r3, r0, CX_PT
    LD r5, r3, 0
    SHRI r5, 28
    CALL cr_libra
    JMP ccm_f
ccm_u:
    LI r1, 7
    ST r1, r0, CX_O1
    CALL cr_suma
    JNZ r1, sal_x
    CALL cr_cierra
    JNZ r1, sal_x
    LD r1, r0, CT_MO            ; tk64
    JNZ r1, sal_0
    ST r0, r0, V_DOS
    CALL evaluar
    JNZ r1, sal_x
    CALL validar_prueba
    POP lr
    RET
ccm_t:      .word 8, 10, 5, 5, 11, 5, 0, 7, 8, 6           ; palabras de cada clase, mas el RET
ccm_j:      .word ccm_p, ccm_d, ccm_o, ccm_o, ccm_x, ccm_z, 0, ccm_m, ccm_r, ccm_v

ccm_p:                          ; (en r1 esta la columna i) partir
    PUSH lr
    LD r4, r0, CS_C
    JZ r4, ccp_1
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    CALL emit_i
ccp_1:
    LI r1, OP_MOV
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_DIVI
    CALL cr_k1
    LI r1, OP_MODI
    LI r2, 2
    CALL cr_kk
ccp_2:
    LI r2, 1
    LD r4, r0, CX_O1
    CALL cr_st
    LI r2, 2
    LD r4, r0, CX_O2
    POP lr
    JMP cr_st
ccm_d:                          ; dividir por otra columna
    PUSH lr
    LI r2, 2
    LD r4, r0, CX_J
    CALL cr_ld
    LD r1, r0, CS_C
    JZ r1, ccd_1
    LI r1, OP_ADD
    CALL cr_oo
    LI r1, OP_ADDI
    LI r2, 1
    LI r3, 0
    LI r4, 65535
    CALL emit_i
ccd_1:
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_DIV
    CALL cr_oo
    LI r1, OP_MOD
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LI r2, 1
    LD r4, r0, CX_O1
    CALL cr_st
    LI r2, 3
    LD r4, r0, CX_O2
    POP lr
    JMP cr_st
ccm_o:                          ; suma, resta, producto
    PUSH lr
    LI r2, 2
    LD r4, r0, CX_J
    CALL cr_ld
    LD r1, r0, CS_C
    MOV r2, r1
    SEQI r2, 2
    JNZ r2, cco_r
    LD r1, r1, cco_t
    CALL cr_oo
cco_1:
    LI r2, 1
cco_2:
    LD r4, r0, CX_O1
    POP lr
    JMP cr_st
cco_r:                          ; j - i
    LI r1, OP_SUB
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r2, 2
    JMP cco_2
cco_t:      .word OP_ADD, OP_SUB, OP_SUB, OP_MUL
ccm_x:                          ; el mayor ; la distancia
    PUSH lr
    LI r2, 2
    LD r4, r0, CX_J
    CALL cr_ld
    LI r1, OP_MOV
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLT
    LI r2, 3
    LI r3, 2
    LI r4, 0
    CALL emit_i
    LD r1, r0, CS_C
    SEQI r1, 4
    JZ r1, ccx_a
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 1
    CALL emit_i
    LI r1, OP_MOV
    CALL cr_oo
    JMP cco_1
ccx_a:
    LI r1, OP_SUB
    CALL cr_oo
    LI r1, OP_JZ
    LI r2, 3
    LI r3, 0
    LI r4, 3
    CALL emit_i
    LI r1, OP_LI
    LI r2, 3
    LI r3, 0
    LI r4, 0
    CALL emit_i
    LI r1, OP_SUB
    LI r2, 3
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_MOV
    LI r2, 1
    LI r3, 3
    LI r4, 0
    CALL emit_i
    JMP cco_1
ccm_z:                          ; multiplo (o resto c)
    PUSH lr
    LI r1, OP_MODI
    CALL cr_k1
    LI r1, OP_SEQI
    LI r2, 1
    LI r3, 0
    LD r4, r0, CS_C
    CALL emit_i
    JMP cco_1
ccm_m:                          ; el mayor entre la columna y un numero
    PUSH lr
    LI r1, OP_MOV
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_SLTI
    LI r2, 2
    CALL cr_kk
    LI r1, OP_JZ
    LI r2, 2
    LI r3, 0
    LI r4, 1
    CALL emit_i
    LI r1, OP_LI
    CALL cr_k1
    JMP cco_1
ccm_r:                          ; cambio de base
    PUSH lr
    LI r1, OP_MOV
    LI r2, 2
    LI r3, 1
    LI r4, 0
    CALL emit_i
    LI r1, OP_MODI
    LI r2, 2
    CALL cr_kk
    LI r1, OP_DIVI
    CALL cr_k1
    LI r1, OP_MULI
    LI r2, 1
    LI r3, 0
    LD r4, r0, CS_C
    CALL emit_i
    LI r1, OP_ADD
    CALL cr_oo
    JMP cco_1
ccm_v:                          ; i * k + j
    PUSH lr
    LI r1, OP_MULI
    CALL cr_k1
    LI r2, 2
    LD r4, r0, CX_J
    CALL cr_ld
    LI r1, OP_ADD
    CALL cr_oo
    JMP cco_1

cr_suma:                        ; la suma del paso CX_H, en el canal CX_O1 -> r1 = 0
    PUSH lr
    LD r1, r0, PRO_N
    SLTI r1, 9
    JNZ r1, csu_0
    CALL cr_cierra
    JNZ r1, sal_x
csu_0:
    LD r7, r0, CX_H
    LD r3, r7, CX_OF
    LD r1, r3, 0
    ANDI r1, 1023
    ST r1, r0, CX_NT
    ADDI r3, 1
    ST r3, r0, CX_PT
    ADD r3, r1
    LD r4, r3, 0                ; la constante: si es negativa se resta al final
    ST r4, r0, CX_PF
    MOV r1, r4
    SHRI r1, 31
    JZ r1, csu_1
    LI r4, 0
csu_1:
    LI r1, OP_LI
    LI r2, 1
    LI r3, 0
    CALL emit_i
csu_l:
    LD r1, r0, PRO_N            ; si no entra otro termino, sigue en otro modulo
    SLTI r1, 12
    JNZ r1, csu_2
    LI r2, 1
    LD r4, r0, CX_O1
    CALL cr_st
    CALL cr_cierra
    JNZ r1, sal_x
    LD r4, r0, CX_O1
    CALL cr_ld1
csu_2:
    LD r1, r0, CX_NT
    JZ r1, csu_k
    ADDI r1, -1
    ST r1, r0, CX_NT
    LD r3, r0, CX_PT
    LD r5, r3, 0
    ADDI r3, 1
    ST r3, r0, CX_PT
    MOV r4, r5
    SHRI r4, 28
    LD r4, r4, CX_CA
    LI r2, 2
    CALL cr_ld
    MOV r4, r5
    SHLI r4, 5
    SHRI r4, 5
    MOV r1, r4
    SEQI r1, 1
    JNZ r1, csu_3
    LI r1, OP_MULI
    LI r2, 2
    LI r3, 0
    CALL emit_i
csu_3:
    SHRI r5, 27
    ANDI r5, 1
    LI r1, OP_ADD
    JZ r5, csu_4
    LI r1, OP_SUB
csu_4:
    CALL cr_oo
    JMP csu_l
csu_k:
    LD r1, r0, CX_PF
    CALL cr_abs
    JZ r2, csu_f
    MOV r4, r1
    LI r1, OP_LI
    LI r2, 2
    LI r3, 0
    CALL emit_i
    LI r1, OP_SUB
    CALL cr_oo
csu_f:
    LI r2, 1
    LD r4, r0, CX_O1
    CALL cr_st
    JMP sal_0

; ---- la mejor, y otra para preguntar -----------------------------------------
cr_otras:                       ; r1 = fila, r2 = cuantas: las mismas columnas, en esas filas -> r1 = 0 ; 1 si algun paso no sirve (se mira solo desde la fila 0)
    PUSH lr
    ST r1, r0, CR_F0
    ST r2, r0, CR_FN
    LD r1, r0, CR_NC
    ST r1, r0, CX_NC
    LD r1, r0, CR_FL
    ST r1, r0, CX_FL
    LD r1, r0, CR_NI
    ST r1, r0, CR_NC
    ST r0, r0, CR_FL
    ST r0, r0, CX_H
can_l:
    LD r7, r0, CX_H
    LD r1, r0, CR_LEN
    SUB r1, r7
    JZ r1, can_p
    LD r1, r7, CR_GN
    ANDI r1, 15
    ST r1, r0, CS_KD
    LD r1, r7, CR_PI
    ST r1, r0, CS_I
    LD r1, r7, CR_PJ
    ST r1, r0, CS_J
    LD r1, r7, CR_TK
    ST r1, r0, CS_K
    LD r1, r7, CR_TC
    ST r1, r0, CS_C
    CALL cr_paso
    JNZ r1, can_p
    LD r7, r0, CX_H
    ADDI r7, 1
    ST r7, r0, CX_H
    JMP can_l
can_p:
    ST r0, r0, CR_F0
    LD r2, r0, CR_K
    ST r2, r0, CR_FN
    LD r2, r0, CX_NC
    ST r2, r0, CR_NC
    LD r2, r0, CX_FL
    ST r2, r0, CR_FL
    POP lr
    RET

cr_anota:                       ; la regla CR_AC vale (puntaje CR_PP): es la mejor? si no, da distinto en alguna entrada de sondeo?
    PUSH lr
    LI r1, 20
    LI r2, CR_NP
    CALL cr_otras
    LI r9, CR_NP
can_q:
    ADDI r9, -1
    LD r2, r0, CR_KT
    LD r7, r0, CR_M
can_r:
    ADDI r7, -1
    LD r1, r7, CR_ID
    MULI r1, 48
    ADD r1, r9
    LD r1, r1, CR_V+20
    LD r3, r7, CR_MU
    MUL r1, r3
    ADD r2, r1
    JNZ r7, can_r
    CALL ct_corta               ; tk64
    MOV r1, r2
    LI r3, 60000
    SLT r1, r3
    JNZ r1, can_s
    LI r2, 65535                ; (no es una salida posible: no se compara)
can_s:
    ST r2, r9, CR_P3
    JNZ r9, can_q
    LD r1, r0, CR_HAY
    JZ r1, can_n
    LI r1, CR_P1
    CALL cr_dif                 ; r4 = 1 si da distinto que la mejor
    LD r1, r0, CR_PP
    LD r2, r0, CR_PM
    SLT r1, r2
    JZ r1, can_o
    JZ r4, can_m                ; mas sencilla: es la mejor ; la que era pasa a ser la otra
    LI r1, CR_P1
    LI r2, CR_P2
    LI r3, CR_NP
    CALL copiar
    LD r1, r0, CR_PM
    ST r1, r0, CR_PA
    LI r1, 1
    ST r1, r0, CR_HO
    JMP can_g
can_m:
    LI r1, CR_P2                ; (da lo mismo que la que era: la otra sigue si tambien es distinta de esta)
    CALL cr_dif
    LD r1, r0, CR_HO
    AND r1, r4
    ST r1, r0, CR_HO
    JMP can_g
can_o:
    JZ r4, sal_x
    LD r1, r0, CR_HO
    JZ r1, can_h
    LD r1, r0, CR_PP
    LD r2, r0, CR_PA
    SLT r1, r2
    JZ r1, sal_x
can_h:                          ; la otra: la mas sencilla de las que dan distinto
    LI r1, 1
    ST r1, r0, CR_HO
    LD r1, r0, CR_PP
    ST r1, r0, CR_PA
    LI r1, CR_P3
    LI r2, CR_P2
    LI r3, CR_NP
    CALL copiar
    JMP sal_x
can_n:                          ; la primera: se sigue un poco mas y se corta
    LI r1, 1
    ST r1, r0, CR_HAY
    LIW r1, CR_SEG0
    CALL cr_limite
can_g:
    LD r1, r0, CR_PP
    ST r1, r0, CR_PM
    LD r1, r0, CR_ET
    SHLI r1, 8
    LD r2, r0, CR_IX
    OR r1, r2
    ST r1, r0, CR_SX
    LI r1, CR_P3
    LI r2, CR_P1
    LI r3, CR_NP
    CALL copiar
    LI r1, CR_AC
    LI r2, CR_BE
    LI r3, 32
    CALL copiar
    POP lr
    RET

cr_dif:                         ; r1 = sondeos de otra -> r4 = 1 si CR_P3 da distinto en alguna entrada que vale
    LI r4, 0
    LD r5, r0, CR_NV
    MOV r6, r1
cdf_l:
    JZ r5, cdf_f
    ADDI r5, -1
    LD r2, r5, CR_P3
    MOV r1, r6
    ADD r1, r5
    LD r3, r1, 0
    MOV r1, r2
    SUB r1, r3
    JZ r1, cdf_l
    SEQI r2, 65535
    JNZ r2, cdf_l
    SEQI r3, 65535
    JNZ r3, cdf_l
    LI r4, 1
cdf_f:
    RET

; ---- buscar ---------------------------------------------------------------------
cr_lgd:                         ; r11 = CR_K: CR_LGD, cuanto dice cada una de esas salidas
    PUSH lr
    LI r10, CR_Y                ; las salidas: menor, mayor, divisor comun de lo que se separan, y parejas iguales
    LD r7, r0, CR_Y
    MOV r8, r7
    MOV r9, r11
cri_y:
    ADDI r9, -1
    LD r1, r9, CR_Y
    MOV r2, r1
    SLT r2, r7
    JZ r2, cri_y1
    MOV r7, r1
cri_y1:
    MOV r2, r8
    SLT r2, r1
    JZ r2, cri_y2
    MOV r8, r1
cri_y2:
    JNZ r9, cri_y
    LI r6, 0
    MOV r9, r11
cri_g:
    ADDI r9, -1
    LD r1, r9, CR_Y
    SUB r1, r7
cri_g1:
    JZ r1, cri_g2
    MOV r2, r6
    MOD r2, r1
    MOV r6, r1
    MOV r1, r2
    JMP cri_g1
cri_g2:
    JNZ r9, cri_g
    SUB r8, r7
    ST r6, r0, CR_GD            ; tk67
    LI r1, 1
    JZ r6, cri_n
    DIV r8, r6
    ADD r1, r8
cri_n:
    MOV r2, r1
    SLTI r2, 4097
    JNZ r2, cri_n1
    LI r1, 4096
cri_n1:
    CALL cr_lg4
    ST r1, r0, CR_LGD
    CALL cr_h4                  ; (r4 = parejas iguales ; 1 si no hay)
    MOV r5, r1
    MOV r1, r4
    SLTI r1, 2
    JNZ r1, sal_x
    LD r1, r0, CR_LGD
    MOV r2, r5
    SLT r2, r1
    JZ r2, sal_x
    ST r5, r0, CR_LGD
    POP lr
    RET

cr_ini:                         ; los ejemplos (todos) en columnas ; cotas ; cuanto dice cada salida ; y las entradas de sondeo
    PUSH lr
    LD r12, r0, TK_NIN
    ST r12, r0, CR_NI
    LD r11, r0, TK_K
    ST r11, r0, CR_K
    ST r11, r0, CR_FN
    ST r0, r0, CR_F0
    ST r0, r0, CR_HAY
    ST r0, r0, CR_HO
    LI r9, MGEN+4
    LI r10, 0                   ; r10 = fila
    ST r0, r0, CR_MX
    ST r0, r0, CR_MX+1
    ST r0, r0, CR_MX+2
cri_f:
    LI r8, 0                    ; r8 = columna
cri_c:
    LD r1, r9, 0
    ADDI r9, 1
    MOV r2, r8
    MULI r2, 48
    ADD r2, r10
    ST r1, r2, CR_V
    LD r2, r8, CR_MX
    SLT r2, r1
    JZ r2, cri_m
    ST r1, r8, CR_MX
cri_m:
    ADDI r8, 1
    MOV r1, r8
    SUB r1, r12
    JNZ r1, cri_c
    LD r1, r9, 0
    ADDI r9, 1
    ST r1, r10, CR_Y
    ADDI r10, 1
    MOV r1, r10
    SUB r1, r11
    JNZ r1, cri_f
    CALL cr_lgd
cri_s:                          ; sondeos: para cada entrada, mezclas de las de los ejemplos (con una sola, puntos medios) ; la mitad, corridas a un
    LI r13, 0                   ;    multiplo de un numero comun o de otra entrada.  Dentro de lo que se vio, tambien en x mod 100 (horas, fechas)
    LI r12, 0                   ; r13 = intento, r12 = cuantas van
cri_t:
    ST r12, r0, CR_NV
    MOV r1, r12
    SEQI r1, CR_NP
    JNZ r1, sal_x
    MOV r1, r13
    SEQI r1, 400
    JNZ r1, sal_x
    LD r11, r0, CR_K
    MOV r9, r13
    MOD r9, r11                 ; r9 = un ejemplo
    MOV r8, r13
    DIV r8, r11
    MOV r7, r8
    DIV r7, r11                 ; r7 = vuelta
    ADD r8, r9
    ADDI r8, 1
    MOD r8, r11                 ; r8 = otro
    LD r10, r0, CR_NI
    LI r6, 0                    ; r6 = entrada
cri_e:
    MOV r5, r6
    MULI r5, 48
    MOV r1, r5
    ADD r1, r9
    LD r1, r1, CR_V
    MOV r2, r5
    ADD r2, r8
    LD r2, r2, CR_V
    MOV r3, r10
    SEQI r3, 1
    JZ r3, cri_e1
    ADD r1, r2                  ; una entrada: el punto medio
    SHRI r1, 1
    ADD r1, r7
    JMP cri_e2
cri_e1:
    MOV r3, r6                  ; a de uno, b del otro, c de uno o del otro segun la vuelta
    SHRI r3, 1
    AND r3, r7
    MOV r4, r6
    ANDI r4, 1
    XOR r3, r4
    JZ r3, cri_e2
    MOV r1, r2
cri_e2:
    ADD r5, r12
    ST r1, r5, CR_V+20
    ADDI r6, 1
    MOV r1, r6
    SUB r1, r10
    JNZ r1, cri_e
    MOV r1, r13
    ANDI r1, 1
    JZ r1, cri_v
    MOV r5, r13                 ; corrida: r5 = que numero ; r6 = que entrada
    SHRI r5, 1
    MODI r5, 10
    MOV r6, r5
    MOD r6, r10
    LD r3, r5, CR_LFN
    MOV r1, r10
    SEQI r1, 1
    JNZ r1, cri_w
    SLTI r5, 5
    JNZ r5, cri_w
    MOV r1, r13                 ; el valor de otra entrada
    SHRI r1, 5
    MOV r2, r10
    ADDI r2, -1
    MOD r1, r2
    ADD r1, r6
    ADDI r1, 1
    MOD r1, r10
    MULI r1, 48
    ADD r1, r12
    LD r3, r1, CR_V+20
cri_w:
    MULI r6, 48
    ADD r6, r12
    LD r1, r6, CR_V+20
    MOV r2, r1
    MOD r2, r3
    SUB r1, r2
    ST r1, r6, CR_V+20
cri_v:                          ; vale? r6 = entrada
    LI r6, 0
cri_v1:
    MOV r5, r6
    MULI r5, 48
    MOV r1, r5
    ADD r1, r12
    LD r1, r1, CR_V+20          ; r1 = x
    MOV r2, r1
    MODI r2, 100                ; r2 = x mod 100
    MOV r4, r11
    LI r3, 0                    ; bits: 1 hay uno mayor o igual, 2 hay uno menor o igual, 4 hay uno con el resto mayor o igual
    ADD r5, r11
cri_v2:
    ADDI r5, -1
    LD r7, r5, CR_V
    MOV r8, r7
    SLT r8, r1
    XORI r8, 1
    OR r3, r8
    MOV r8, r1
    SLT r8, r7
    XORI r8, 1
    SHLI r8, 1
    OR r3, r8
    MODI r7, 100
    SLT r7, r2
    XORI r7, 1
    SHLI r7, 2
    OR r3, r7
    ADDI r4, -1
    JNZ r4, cri_v2
    SEQI r3, 7
    JZ r3, cri_x
    ADDI r6, 1
    MOV r1, r6
    SUB r1, r10
    JNZ r1, cri_v1
    LI r9, 0                    ; que no este entre los ejemplos ni entre las anteriores
cri_u:
    MOV r1, r9
    SUB r1, r11
    JNZ r1, cri_u1
    LI r9, 20
cri_u1:
    MOV r1, r12
    ADDI r1, 20
    SUB r1, r9
    JZ r1, cri_si
    MOV r5, r9
    MOV r4, r12
    ADDI r4, 20
    MOV r6, r10
cri_u2:
    LD r1, r5, CR_V
    LD r2, r4, CR_V
    SUB r1, r2
    JNZ r1, cri_u3
    ADDI r5, 48
    ADDI r4, 48
    ADDI r6, -1
    JNZ r6, cri_u2
    JMP cri_x                   ; repetida
cri_u3:
    ADDI r9, 1
    JMP cri_u
cri_si:
    ADDI r12, 1
cri_x:
    ADDI r13, 1
    JMP cri_t

cr_corre:                       ; la etapa CR_ET, desde el esqueleto CR_IX, hasta CR_TOP -> r1 = 0 si llego al final, 1 si se corto
    PUSH lr
    LD r1, r0, CR_ET
    LI r2, CR_LFN
    LI r3, CR_LFC
    SEQI r1, 1
    JZ r1, cco_a
    LI r2, LB_NU                ; con los numeros de lo aprendido
    LD r3, r0, LB_NN
cco_a:
    ST r2, r0, CR_LA
    ST r3, r0, CR_NQ+1
    SHLI r3, 2
    ST r3, r0, CR_NQ+7
    LI r1, 1
    ST r1, r0, CR_NQ
    ST r1, r0, CR_NQ+6
    LI r1, 126
    ST r1, r0, CR_NQ+2
    LI r1, 1022
    ST r1, r0, CR_NQ+3
    LI r1, 11
    ST r1, r0, CR_NQ+4
    LI r1, 127
    ST r1, r0, CR_NQ+5
    LD r1, r0, LB_N
    ST r1, r0, CR_NQ+8
    SHLI r1, 3
    ST r1, r0, CR_NQ+9
cco_l:
    LD r1, r0, CR_ET
    MULI r1, 3
    LD r2, r0, CR_NI
    ADD r1, r2
    LD r1, r1, cr_lis-1
    LD r2, r0, CR_IX
    ADD r1, r2
    LD r1, r1, 0
    JZ r1, sal_x                ; (r1 = 0)
    CALL cr_esq
    JNZ r1, sal_x
    ST r0, r0, CR_SEG
    LD r1, r0, CR_IX
    ADDI r1, 1
    ST r1, r0, CR_IX
    JMP cco_l

cr_limite:                      ; r1 = pasos: CR_TOP = el reloj mas eso, sin pasar de MP_LIM
    LD r2, r0, CLOCK
    ADD r1, r2
    LIW r2, MP_LIM
    MOV r3, r1
    SLT r3, r2
    JNZ r3, clm_f
    MOV r1, r2
clm_f:
    ST r1, r0, CR_TOP
    RET

cr_aprend:                      ; lo aprendido: r1 = pasos -> CR_HAY ; (CU_L = etapa << 8 | esqueleto por donde va ; 0x200 = termino)
    PUSH lr
    CALL cr_limite
cap_l:
    LD r1, r0, CU_L
    MOV r2, r1
    SHRI r2, 8
    ST r2, r0, CR_ET
    ANDI r1, 255
    ST r1, r0, CR_IX
    ST r0, r0, CR_SEG
    SEQI r2, 2
    JNZ r2, sal_x
    LD r1, r0, CR_ET            ; (sin reglas, o sin numeros, no hay nada que recorrer)
    LD r2, r1, LB_N
    JZ r2, cap_s
    CALL cr_corre
    JNZ r1, cap_c
cap_s:
    LD r1, r0, CR_ET
    ADDI r1, 1
    SHLI r1, 8
    ST r1, r0, CU_L
    LD r1, r0, CR_HAY
    JZ r1, cap_l
    JMP sal_x
cap_c:
    LD r1, r0, CR_ET
    SHLI r1, 8
    LD r2, r0, CR_IX
    OR r1, r2
    ST r1, r0, CU_L
    JMP sal_x

cr_base:                        ; lo de siempre, desde donde quedo (CU_IX, CU_LV y las posiciones CU_P): r1 = pasos -> CR_HAY ; r1 = 0 si llego al final
    PUSH lr
    CALL cr_limite
    LI r1, 2
    ST r1, r0, CR_ET
    LD r1, r0, CU_IX
    ST r1, r0, CR_IX
    LD r7, r0, CU_LV            ; 0 = desde el principio del esqueleto ; 1 + nivel
    ST r7, r0, CR_SEG
cba_u:
    JZ r7, cba_c
    ADDI r7, -1
    LD r1, r7, CU_P             ; posicion: i | j << 4 | q << 8 | o << 20
    MOV r2, r1
    ANDI r2, 15
    ST r2, r7, CR_PI
    MOV r2, r1
    SHRI r2, 4
    ANDI r2, 15
    ST r2, r7, CR_PJ
    MOV r2, r1
    SHLI r2, 12
    SHRI r2, 20
    ST r2, r7, CR_PQ
    SHRI r1, 20
    SEQI r1, 4095
    JZ r1, cba_o
    LI r1, 0
    ADDI r1, -1
    ST r1, r7, CR_PO
    JMP cba_u
cba_o:
    LD r1, r7, CU_P
    SHRI r1, 20
    ST r1, r7, CR_PO
    JMP cba_u
cba_c:
    CALL cr_corre
    LD r2, r0, CR_IX
    ST r2, r0, CU_IX
    ST r0, r0, CU_LV
    JZ r1, sal_x
    LD r7, r0, CR_LV            ; cortado: por donde iba
    ADDI r7, 1
    ST r7, r0, CU_LV
cba_p:
    ADDI r7, -1
    LD r1, r7, CR_PO
    SHLI r1, 12
    LD r2, r7, CR_PQ
    OR r1, r2
    SHLI r1, 4
    LD r2, r7, CR_PJ
    OR r1, r2
    SHLI r1, 4
    LD r2, r7, CR_PI
    OR r1, r2
    ST r1, r7, CU_P
    JNZ r7, cba_p
    JMP sal_1

cr_pone:                        ; la mejor (CR_BE) queda instalada ; si hay otra que da distinto, la pregunta -> r1 = 0
    PUSH lr
    LI r10, CR_BE
    CALL cr_comp
    JNZ r1, sal_x
    LI r1, 1
    ST r1, r0, CR_ON
    LI r1, 11
    ST r1, r0, DR_SHOW
    ST r0, r0, TK_HINT
    ST r0, r0, TK_H2
    ST r0, r0, TK_H3
    LD r1, r0, CR_HO
    JZ r1, ct_multiplo          ; tk64
    SEQI r1, 1                  ; (2: ya la conocia)
    JZ r1, sal_0
    LD r1, r0, CR_PRG           ; (no mas de 4 preguntas por problema)
    MOV r2, r1
    SLTI r2, 4
    JZ r2, sal_0
    ADDI r1, 1
    ST r1, r0, CR_PRG
    LI r5, 0
cpn_l:
    LD r1, r5, CR_P1
    LD r2, r5, CR_P2
    MOV r3, r1
    SUB r3, r2
    JZ r3, cpn_n
    SEQI r1, 65535
    JNZ r1, cpn_n
    SEQI r2, 65535
    JZ r2, cpn_f
cpn_n:
    ADDI r5, 1
    LD r1, r0, CR_NV
    SUB r1, r5
    JNZ r1, cpn_l
    JMP sal_0
cpn_f:
    POP lr
cr_pide:                        ; r5 = sondeo: se pregunta por esa entrada
    PUSH lr
    LD r6, r0, CR_NI
    LD r1, r5, CR_V+20
    ADDI r1, 1
    ST r1, r0, TK_HINT
    SLTI r6, 2
    JNZ r6, sal_0
    LD r1, r5, CR_V+68
    ADDI r1, 1
    ST r1, r0, TK_H2
    LD r6, r0, CR_NI
    SLTI r6, 3
    JNZ r6, sal_0
    LD r1, r5, CR_V+116
    ADDI r1, 1
    ST r1, r0, TK_H3
    JMP sal_0

; ---- lo que se guarda: reglas aprendidas y problemas pendientes ----------------
;  P2 = 1024 palabras, sectores 132 a 135 del disco (antes no se usaban):  P2+0 marca ; +1 version (cambia cada vez que aprende una regla) ;
;  LB_U palabras de reglas, y desde LB_D las reglas seguidas, de la que sirvio ultima a la que hace mas ; PE_D: 8 problemas de 96 palabras.
.equ P2,       0x6400           ; (la misma zona en que se lee el resto de la memoria al arrancar)
.equ P2_SEC,   132
.equ P2_MAR,   0x434F4C36
.equ P2_VER,   P2+1
.equ LB_U,     P2+2
.equ LB_D,     P2+4
.equ LB_MAX,   252
.equ PE_D,     P2+256
.equ PE_TAM,   96
.equ PE_MAX,   8
; un problema pendiente: 0 = [1 | entradas << 1 | ejemplos << 3 | reservados << 8 | estado << 12] (0 = libre ; estado: 1 lo resolvio, 2 ya probo todo) ;
;    1 version con que probo lo aprendido ; 2 .. 10 por donde va (CU_L .. CU_P+5) ; 11 arranques practicando ; 12 los datos, de a dos por palabra ;
;    52 la regla ; 84 de que esqueleto salio, y 85 .. 87 la entrada que falta preguntar
.equ LB_P,     0x5E70           ; donde empieza cada regla (24)
.equ LB_N,     0x5E88           ; cuantas hay
.equ LB_NN,    0x5E89           ; cuantos numeros distintos usan (hasta 8), y cuales
.equ LB_NU,    0x5E8A
.equ CU_L,     0x5E92           ; por donde va: lo aprendido (etapa << 8 | esqueleto), lo de siempre (esqueleto, 1 + nivel, posiciones)
.equ CU_IX,    0x5E93
.equ CU_LV,    0x5E94
.equ CU_P,     0x5E95
.equ CR_PRG,   0x5E9B           ; preguntas que hizo
.equ PE_ACT,   0x5E9C           ; el problema pendiente de esta sesion, mas 1
.equ PE_NUE,   0x5E9D           ; una correccion sin regla: 1 = problema nuevo, 2 = ya era pendiente ; 2 mas si despues la persona dijo una vez que esta bien
.equ TK_H3,    0x5E9E           ; tercera entrada de la sugerencia + 1
.equ PR_I,     0x5E9F           ; (practicar)
.equ PR_Q,     0x5EA0
.equ PR_T,     0x5EA1
.equ P2_SU,    0x5EA2           ; 1 = P2 cambio y no se escribio
.equ P2_CM,    0x5EA3
.equ CR_YA,    0x5EA4           ; en esta busqueda el buscador de columnas ya paso
.equ LB_UF,    0x5EA5           ; donde esta la suma final de la regla que se reviso ; y de cada una (24)
.equ LB_F,     0x5EA6

p2_disco:                       ; r1 = 1 leer, 2 escribir: P2 <-> disco ; usa r1, r2
    ST r1, r0, P2_CM
    LI r2, 4
pdd_l:
    ADDI r2, -1
    MOV r1, r2
    ADDI r1, P2_SEC
    ST r1, r0, DISK_SEC
    MOV r1, r2
    SHLI r1, 8
    ADDI r1, P2
    ST r1, r0, DISK_ADDR
    LD r1, r0, P2_CM
    ST r1, r0, DISK_CMD
    JNZ r2, pdd_l
    ST r0, r0, P2_SU
p2e_f:
    RET
p2_escribir:                    ; (de tk_escribir) si cambio algo
    LD r1, r0, P2_SU
    JZ r1, p2e_f
    LI r1, 2
    JMP p2_disco

p2_iniciar:                     ; al arrancar: lo guardado, si esta sano ; si no, vacio
    PUSH lr
    LI r1, 1
    CALL p2_disco
    LD r1, r0, P2
    LIW r2, P2_MAR
    SUB r1, r2
    JNZ r1, p2i_v
    LD r1, r0, LB_U
    SLTI r1, LB_MAX+1
    JZ r1, p2i_v
    CALL lb_tabla
    JNZ r1, p2i_v
    LI r5, PE_D
p2i_p:                          ; un problema con datos imposibles se borra
    LD r1, r5, 0
    MOV r2, r1
    SHRI r2, 1
    ANDI r2, 3                  ; entradas: 1 a 3
    SEQI r2, 0
    MOV r3, r1
    SHRI r3, 3
    ANDI r3, 31                 ; ejemplos: 8 a 20
    ADDI r3, -8
    SLTI r3, 13
    XORI r3, 1
    OR r2, r3
    SHRI r1, 8
    ANDI r1, 3                  ; reservados: 2
    ADDI r1, -2
    OR r1, r2
    JZ r1, p2i_q
    ST r0, r5, 0
p2i_q:
    ADDI r5, PE_TAM
    MOV r1, r5
    ADDI r1, 0-PE_D-768
    JNZ r1, p2i_p
    JMP p2i_f
p2i_v:
    LI r1, 1024
p2i_z:
    ADDI r1, -1
    ST r0, r1, P2
    JNZ r1, p2i_z
    LIW r1, P2_MAR
    ST r1, r0, P2
    CALL lb_tabla
p2i_f:
    ST r0, r0, PE_ACT
    ST r0, r0, PE_NUE
    ST r0, r0, CR_ON
    ST r0, r0, CR_PRG
    LI r1, 65535                ; tk64
    ST r1, r0, CT_EX
    ST r0, r0, P2_SU
    POP lr
    RET

lb_tabla:                       ; LB_P, LB_N y los numeros de las reglas guardadas -> r1 = 0 si estan sanas
    PUSH lr
    ST r0, r0, LB_N
    ST r0, r0, LB_NN
    LI r8, LB_D
    LD r9, r0, LB_U
    ADD r9, r8                  ; r9 = donde terminan
lbt_l:
    MOV r1, r9
    SUB r1, r8
    JZ r1, sal_x                ; (r1 = 0)
    CALL lb_sana
    JNZ r1, sal_x
    LD r7, r0, LB_N
    MOV r1, r7
    SLTI r1, 24
    JZ r1, sal_1
    ST r8, r7, LB_P
    LD r1, r0, LB_UF
    ST r1, r7, LB_F
    ADDI r7, 1
    ST r7, r0, LB_N
    MOV r8, r11
    JMP lbt_l

lb_sana:                        ; r8 = regla, r9 = hasta donde puede llegar -> r1 = 0 si esta sana, r11 = donde termina ; sus numeros, a la lista ; usa r2, r3, r7, r10 .. r13
    PUSH lr
    LD r10, r8, 0
    MOV r11, r10
    ANDI r11, 255               ; r11 = largo
    MOV r1, r11
    ADDI r1, -4
    SLTI r1, 28                 ; de 4 a 31
    JZ r1, sal_1
    ADD r11, r8                 ; donde termina esta
    MOV r1, r9
    SLT r1, r11
    JNZ r1, sal_1
    MOV r7, r10
    SHRI r7, 8
    ANDI r7, 15                 ; r7 = columnas que hay
    MOV r1, r7
    ADDI r1, -1
    SLTI r1, 3
    JZ r1, sal_1
    SHRI r10, 12                ; r10 = pasos
    MOV r1, r10
    ADDI r1, -1
    SLTI r1, 15
    JZ r1, sal_1
    MOV r12, r8
    ADDI r12, 1
lbt_p:                          ; cada paso: una clase que existe, y termina justo donde dice
    MOV r1, r12
    SLT r1, r11
    JZ r1, sal_1
    LD r1, r12, 0
    ADDI r12, 1
    CALL cp_dec
    LD r1, r0, CS_KD
    MOV r2, r1
    SLTI r2, KF+1
    JZ r2, sal_1
    LI r3, 0x440                ; (KW y KP no se guardan)
    SHR r3, r1
    ANDI r3, 1
    JNZ r3, sal_1
    LD r2, r0, CS_I             ; lee columnas que ya estan
    SLT r2, r7
    JZ r2, sal_1
    LD r2, r0, CS_J
    SLT r2, r7
    JZ r2, sal_1
    ADDI r7, 1
    MOV r2, r1
    SEQI r2, KF
    JZ r2, lbt_n
    ST r12, r0, LB_UF
    LD r1, r0, CS_K
lbt_k:
    JZ r1, lbt_k1
    ADDI r1, -1
    LD r2, r12, 0
    ADDI r12, 1
    SHRI r2, 28
    ADDI r2, 1
    SLT r2, r7
    JNZ r2, lbt_k
    JMP sal_1
lbt_k1:
    ADDI r12, 1
    JMP lbt_s
lbt_n:
    MOV r2, r1
    SLTI r2, 2                  ; (partir y dividir hacen dos)
    ADD r7, r2
    MOV r2, r7
    SLTI r2, 16
    JZ r2, sal_1
    LI r2, 0x381                ; las clases con numero: partir, mayor con un numero, cambio de base, i * k + j
    SHR r2, r1
    ANDI r2, 1
    JZ r2, lbt_s
    MOV r13, r1
    LD r1, r0, CS_K
    CALL lb_num
    SEQI r13, KR
    JZ r13, lbt_s
    LD r1, r0, CS_C
    CALL lb_num
lbt_s:
    ADDI r10, -1
    JNZ r10, lbt_p
    LD r1, r0, CS_KD            ; el ultimo paso es la suma, y termina justo
    SEQI r1, KF
    JZ r1, sal_1
    MOV r1, r12
    SUB r1, r11
    POP lr
    RET

lb_num:                         ; r1 = numero: a la lista de numeros de lo aprendido (de 2 en adelante, sin repetir, hasta 8) ; usa r2, r3
    MOV r2, r1
    SLTI r2, 2
    JNZ r2, lbn_f
    LD r2, r0, LB_NN
lbn_l:
    JZ r2, lbn_n
    ADDI r2, -1
    LD r3, r2, LB_NU
    SUB r3, r1
    JNZ r3, lbn_l
lbn_f:
    RET
lbn_n:
    LD r2, r0, LB_NN
    MOV r3, r2
    SLTI r3, 8
    JZ r3, lbn_f
    ST r1, r2, LB_NU
    ADDI r2, 1
    ST r2, r0, LB_NN
    RET

lb_guardar:                     ; la regla instalada (CR_BE) pasa a ser la primera de las aprendidas ; si no entra se olvidan las que hace mas que no sirven
    PUSH lr
    LI r1, 1
    ST r1, r0, P2_SU
    LD r9, r0, CR_BE
    ANDI r9, 255                ; r9 = largo
    LI r7, 0                    ; ya estaba?
lbg_b:
    LD r1, r0, LB_N
    SUB r1, r7
    JZ r1, lbg_n
    LD r8, r7, LB_P
    MOV r6, r9
    LI r5, CR_BE
lbg_c:
    LD r1, r5, 0
    LD r2, r8, 0
    SUB r1, r2
    JNZ r1, lbg_d
    ADDI r5, 1
    ADDI r8, 1
    ADDI r6, -1
    JNZ r6, lbg_c
    LD r8, r7, LB_P             ; estaba: las de adelante se corren
    JMP lbg_m
lbg_d:
    ADDI r7, 1
    JMP lbg_b
lbg_n:                          ; nueva
    LD r1, r0, P2_VER
    ADDI r1, 1
    ST r1, r0, P2_VER
lbg_o:
    LD r7, r0, LB_N
    MOV r1, r7
    SLTI r1, 16                 ; hasta 16 reglas
    LD r2, r0, LB_U
    MOV r3, r2
    ADD r3, r9
    SLTI r3, LB_MAX+1
    AND r1, r3
    JNZ r1, lbg_e
    ADDI r7, -1                 ; se olvida la ultima
    ST r7, r0, LB_N
    LD r1, r7, LB_P
    ADDI r1, 0-LB_D
    ST r1, r0, LB_U
    JMP lbg_o
lbg_e:
    LI r8, LB_D
    ADD r8, r2                  ; hasta donde se corre
    ADD r2, r9
    ST r2, r0, LB_U
lbg_m:                          ; [LB_D, r8) se corre r9 lugares
    LI r3, LB_D
    MOV r1, r8
    SUB r1, r3
    JZ r1, lbg_f
    ADDI r8, -1
    LD r1, r8, 0
    MOV r2, r8
    ADD r2, r9
    ST r1, r2, 0
    JMP lbg_m
lbg_f:
    LI r1, CR_BE
    LI r2, LB_D
    MOV r3, r9
    CALL copiar
    CALL lb_tabla
    POP lr
    RET

pe_dir:                         ; r1 = problema -> r8 = su direccion
    MULI r1, PE_TAM
    ADDI r1, PE_D
    MOV r8, r1
    RET
pe_act:                         ; el de esta sesion, que va a cambiar -> r8 = su direccion
    LI r1, 1
    ST r1, r0, P2_SU
    LD r1, r0, PE_ACT
    ADDI r1, -1
    JMP pe_dir

pe_contar:                      ; -> r1 = cuantos pendientes hay ; usa r2, r3
    LI r1, 0
    LI r2, PE_D
pec_l:
    LD r3, r2, 0
    ANDI r3, 1
    ADD r1, r3
    ADDI r2, PE_TAM
    MOV r3, r2
    ADDI r3, 0-PE_D-768
    JNZ r3, pec_l
    RET

pe_guardar:                     ; los ejemplos de esta sesion quedan como problema pendiente: en su lugar si ya lo era, en uno libre, o en el que mas se practico
    PUSH lr
    LD r1, r0, PE_ACT
    JNZ r1, peg_s
    LI r1, 0
    LI r6, 0                    ; r6 = el elegido, r7 = cuanto se practico
    LI r7, 0
peg_l:
    MOV r5, r1
    CALL pe_dir
    LD r2, r8, 0
    ANDI r2, 1
    JZ r2, peg_u
    LD r2, r8, 11
    MOV r3, r7
    SLT r3, r2
    JZ r3, peg_n
    MOV r7, r2
    MOV r6, r5
peg_n:
    MOV r1, r5
    ADDI r1, 1
    MOV r2, r1
    SEQI r2, PE_MAX
    JZ r2, peg_l
    MOV r5, r6
peg_u:
    MOV r1, r5
    ADDI r1, 1
    ST r1, r0, PE_ACT
peg_s:
    CALL pe_act
    MOV r1, r8
    LI r2, PE_TAM
peg_z:
    ST r0, r1, 0
    ADDI r1, 1
    ADDI r2, -1
    JNZ r2, peg_z
    LD r1, r0, TK_NT
    SHLI r1, 5
    LD r2, r0, TK_K
    OR r1, r2
    SHLI r1, 2
    LD r2, r0, TK_NIN
    OR r1, r2
    SHLI r1, 1
    ORI r1, 1
    ST r1, r8, 0
    LD r3, r0, TK_NIN           ; los datos, de a dos
    ADDI r3, 1
    LD r2, r0, TK_K
    MUL r3, r2
    LI r1, MGEN+4
    MOV r2, r8
    ADDI r2, 12
peg_d:
    LD r4, r1, 0
    LD r5, r1, 1
    SHLI r5, 16
    OR r4, r5
    ST r4, r2, 0
    ADDI r1, 2
    ADDI r2, 1
    ADDI r3, -2
    MOV r4, r3
    ADDI r4, -1
    SHRI r4, 31
    JZ r4, peg_d
    CALL pe_anota
    POP lr
    RET

pe_anota:                       ; por donde va la busqueda, en el problema PE_ACT
    PUSH lr
    CALL pe_act
    LD r1, r0, P2_VER
    ST r1, r8, 1
    LI r1, CU_L
    MOV r2, r8
    ADDI r2, 2
    LI r3, 9
    CALL copiar
    POP lr
    RET

pe_traer:                       ; r1 = problema: sus ejemplos, a la sesion ; y por donde iba
    PUSH lr
    MOV r2, r1
    ADDI r2, 1
    ST r2, r0, PE_ACT
    CALL pe_dir
    LD r1, r8, 0
    SHRI r1, 1
    MOV r2, r1
    ANDI r2, 3
    ST r2, r0, TK_NIN
    SHRI r1, 2
    MOV r3, r1
    ANDI r3, 31
    ST r3, r0, TK_K
    SHRI r1, 5
    ANDI r1, 3
    ST r1, r0, TK_NT
    ADDI r2, 1
    MUL r3, r2
    LI r1, MGEN+4
    MOV r2, r8
    ADDI r2, 12
pet_d:
    LD r4, r2, 0
    MOV r5, r4
    ANDI r5, 65535
    ST r5, r1, 0
    SHRI r4, 16
    ST r4, r1, 1
    ADDI r1, 2
    ADDI r2, 1
    ADDI r3, -2
    MOV r4, r3
    ADDI r4, -1
    SHRI r4, 31
    JZ r4, pet_d
    CALL pe_sigue
    POP lr
    RET

pe_dato:                        ; r1 = cual, r8 = problema -> r1 = ese dato ; usa r2
    MOV r2, r1
    SHRI r2, 1
    ADD r2, r8
    LD r2, r2, 12
    ANDI r1, 1
    SHLI r1, 4
    SHR r2, r1
    MOV r1, r2
    ANDI r1, 65535
    RET

pe_sigue:                       ; r8 = problema: por donde iba ; si aprendio algo desde entonces, eso se prueba de nuevo desde el principio
    PUSH lr
    MOV r1, r8
    ADDI r1, 2
    LI r2, CU_L
    LI r3, 9
    CALL copiar
    LD r1, r8, 1
    LD r2, r0, P2_VER
    SUB r1, r2
    JZ r1, sal_x
    ST r0, r0, CU_L
    POP lr
    RET

pe_regla:                       ; (los ejemplos del problema PE_ACT, ya en la sesion) su regla guardada, otra vez instalada -> r1 = 0 si sirve
    PUSH lr
    LD r1, r0, PE_ACT
    ADDI r1, -1
    CALL pe_dir
    ADDI r8, 52
    MOV r9, r8
    ADDI r9, 32
    CALL lb_sana
    PUSH r1
    PUSH r8
    CALL lb_tabla               ; (sus numeros no son de lo aprendido)
    POP r8
    POP r1
    JNZ r1, sal_x
    MOV r1, r8
    LI r2, CR_BE
    LI r3, 32
    CALL copiar
    PUSH r8
    CALL cr_ini
    POP r8
    LD r1, r8, 32
    ST r1, r0, CR_SX
    PUSH r8
    CALL cr_pone
    POP r8
    JNZ r1, sal_x
    LD r2, r8, 33               ; lo que faltaba preguntar
    ST r2, r0, TK_HINT
    LD r2, r8, 34
    ST r2, r0, TK_H2
    LD r2, r8, 35
    ST r2, r0, TK_H3
    LI r2, 16                   ; tras una correccion, se sigue desde el esqueleto de esta
    ST r2, r0, RE_ON
    ST r2, r0, TK_MET
    POP lr
    RET

pe_borrar:                      ; el problema de esta sesion ya no esta pendiente
    PUSH lr
    LD r1, r0, PE_ACT
    JZ r1, sal_x
    CALL pe_act
    ST r0, r8, 0
    ST r0, r0, PE_ACT
    POP lr
    RET

; ---- en la sesion ------------------------------------------------------------------
cr_cero:                        ; (tk_buscar, al empezar) el recorrido, desde el principio
    ST r0, r0, CU_L
    ST r0, r0, CU_IX
    ST r0, r0, CU_LV
    ST r0, r0, CR_ON
    ST r0, r0, CR_YA
    RET

pr_ya:                          ; (tk_buscar) estos ejemplos, son los de un problema pendiente (o los mismos y alguno mas)? si ya lo habia resuelto, su regla -> r1 = 0
    PUSH lr                     ;    si no, la busqueda sigue desde donde quedo
    ST r0, r0, PR_I
pry_l:
    LD r1, r0, PR_I
    CALL pe_dir
    LD r9, r8, 0
    MOV r1, r9                  ; hay uno, con las mismas entradas?
    ANDI r1, 7
    LD r11, r0, TK_NIN
    SUB r1, r11
    SUB r1, r11
    ADDI r1, -1
    JNZ r1, pry_n
    SHRI r9, 3
    ANDI r9, 31
    ADDI r11, 1                 ; r11 = datos de cada ejemplo
    MUL r9, r11                 ; r9 = datos del pendiente
    LI r10, 0                   ; r10 = por cual va
pry_e:
    LI r12, 0                   ; r12 = ejemplo de la sesion
pry_x:
    LI r13, 0
pry_j:
    MOV r1, r10
    ADD r1, r13
    CALL pe_dato
    MOV r2, r12
    ADD r2, r13
    LD r2, r2, MGEN+4
    SUB r1, r2
    JNZ r1, pry_o
    ADDI r13, 1
    MOV r1, r13
    SUB r1, r11
    JNZ r1, pry_j
    ADD r10, r11                ; ese esta ; el que sigue
    MOV r1, r10
    SUB r1, r9
    JNZ r1, pry_e
    JMP pry_s
pry_o:
    ADD r12, r11
    LD r1, r0, TK_K
    MUL r1, r11
    SUB r1, r12
    JNZ r1, pry_x
pry_n:
    LD r1, r0, PR_I
    ADDI r1, 1
    ST r1, r0, PR_I
    SEQI r1, PE_MAX
    JZ r1, pry_l
    JMP sal_1
pry_s:                          ; es ese
    LD r1, r0, PR_I
    ADDI r1, 1
    LD r2, r0, PE_ACT
    SUB r2, r1
    JZ r2, pry_1
    ST r1, r0, PE_ACT
    ST r0, r0, PE_NUE
pry_1:
    LD r1, r8, 0
    SHRI r1, 12
    SEQI r1, 1
    JNZ r1, pry_r
    LD r1, r8, 0                ; (con mas ejemplos, desde el principio)
    SHRI r1, 3
    ANDI r1, 31
    LD r2, r0, TK_K
    SUB r1, r2
    JNZ r1, sal_x
    CALL pe_sigue
    JMP sal_1
pry_r:
    CALL pe_regla
    POP lr
    RET

cr_memoria:                     ; (tk_memoria, al final) una de las reglas guardadas como paso cumple todos los ejemplos, tal cual? -> r1 = 0 (queda instalada)
    PUSH lr
    LD r1, r0, TK_NIN
    ST r1, r0, CR_NI
    ST r0, r0, PR_I
crm_l:
    LD r1, r0, PR_I
    LD r2, r0, LB_N
    SUB r2, r1
    JZ r2, sal_1
    LD r10, r1, LB_P
    ADDI r1, 1
    ST r1, r0, PR_I
    LD r1, r10, 0
    SHRI r1, 8
    ANDI r1, 15
    LD r2, r0, TK_NIN
    SUB r1, r2
    JNZ r1, crm_l
    CALL cr_comp
    JNZ r1, crm_l
    LD r1, r0, CX_RG
    LI r2, CR_BE
    LI r3, 32
    CALL copiar
    LI r1, 2
    ST r1, r0, CR_HO
    ST r0, r0, CR_SX
    CALL cr_pone
    POP lr
    RET

cr_rapida:                      ; (tk_metodos) lo aprendido, antes que lo demas -> r1 = 0 si encontro
    PUSH lr
    LD r1, r0, LB_N
    JZ r1, sal_1
    CALL cr_dicen
    JNZ r1, sal_x
    CALL cr_corta
    JNZ r1, crr_p
    LIW r1, 40000000
    CALL cr_aprend
crr_p:
    LD r1, r0, CR_HAY
    JZ r1, sal_1
    CALL cr_pone
    JNZ r1, sal_x
    LI r1, 16                   ; tras una correccion, se sigue desde el esqueleto de esta
    ST r1, r0, RE_ON
    JMP sal_0

cr_corta:                       ; antes que lo aprendido, lo mas corto de la lista de siempre: si no, una cuenta sencilla sale dando la vuelta por algo que aprendio -> r1 = CR_HAY
    PUSH lr
    LIW r1, 30000000
    CALL cr_base
    LD r1, r0, CR_HAY
    POP lr
    RET

cr_vale:                        ; -> r1 = 0 si vale la pena: 6 ejemplos (tk65: antes 8), 4 salidas distintas, y no es una busqueda interna ; deja MP_DY
    ST r0, r0, MP_FA
    LI r2, 6
    JMP mph_1

cr_dicen:                       ; los ejemplos, en columnas -> r1 = 0 si dicen bastante como para que el buscador vaya antes que lo de siempre
    PUSH lr
    CALL cr_vale
    JNZ r1, sal_x
    LD r2, r0, MP_DY            ; la mitad de las salidas o mas se repiten: los ejemplos dicen poco, y primero va todo lo de siempre
    SHLI r2, 1
    LD r1, r0, TK_K
    SLT r1, r2
    JZ r1, sal_1
    CALL cr_ini                 ; si la salida mayor o la menor se repite puede ser un tope o un piso: tambien primero lo de siempre
    LD r5, r0, CR_K
    LI r6, 0                    ; r6 = la mayor, r7 = veces ; r8 = la menor, r9 = veces
    LI r7, 0
    LI r8, 65535
    LI r9, 0
crb_1:
    ADDI r5, -1
    LD r1, r5, CR_Y
    MOV r2, r6
    SLT r2, r1
    JZ r2, crb_2
    MOV r6, r1
    LI r7, 0
crb_2:
    MOV r2, r6
    SEQ r2, r1
    ADD r7, r2
    MOV r2, r1
    SLT r2, r8
    JZ r2, crb_3
    MOV r8, r1
    LI r9, 0
crb_3:
    MOV r2, r8
    SEQ r2, r1
    ADD r9, r2
    JNZ r5, crb_1
    MUL r7, r9
    MOV r1, r7
    SLTI r1, 2
    XORI r1, 1
    POP lr
    RET

cr_sesion:                      ; (tk_buscar, antes de la segunda pasada, que es lo mas caro) -> r1 = 0 si encontro
    PUSH lr
    CALL cr_dicen
    JNZ r1, sal_x
crr_1:
    ST lr, r0, CR_YA            ; (distinto de 0: en esta busqueda ya se hizo)
    CALL cr_ini
    CALL cr_corta
    JNZ r1, crr_p
    LIW r1, 150000000
    CALL cr_aprend
    LD r1, r0, CR_HAY
    JNZ r1, crr_p
    LIW r1, 250000000
    CALL cr_base
    JMP crr_p

cr_otra:                        ; (tras una correccion, o con el ejemplo que se pidio) desde el esqueleto de la que habia: los de antes ya no daban nada
    PUSH lr
    LD r1, r0, CR_SX
    MOV r2, r1
    SHRI r2, 9
    JZ r2, cot_a
    ANDI r1, 255
    ST r1, r0, CU_IX
    LI r1, 0x200
cot_a:
    ST r1, r0, CU_L
    ST r0, r0, CU_LV
    JMP crr_1

; ---- practicar ------------------------------------------------------------------------
pr_uno:                         ; el problema de la sesion, r1 = pasos: lo aprendido (la mitad del tiempo) y lo de siempre, desde donde quedo
    PUSH lr                     ;    -> r1 = 0 si lo resolvio (la regla queda instalada) ; 1 no ; 2 ya probo todo
    LD r2, r0, CLOCK
    ADD r2, r1
    ST r2, r0, PR_T
    CALL tkb_ini
    CALL cr_ini
    LD r1, r0, CU_L
    PUSH r1
    LD r1, r0, PR_T
    LD r2, r0, CLOCK
    SUB r1, r2
    SHRI r1, 1
    PUSH r1
    CALL cr_aprend
    POP r3
    POP r2
    LD r1, r0, CR_HAY
    JNZ r1, crr_p
    LD r1, r0, CU_L             ; con mucho tiempo no termino ni un esqueleto: la proxima vez, el que sigue
    SUB r1, r2
    JNZ r1, pru_1
    SEQI r2, 0x200
    JNZ r2, pru_1
    LIW r1, 400000000
    SLT r1, r3
    LD r2, r0, CU_L
    ADD r2, r1
    ST r2, r0, CU_L
pru_1:
    LD r1, r0, PR_T
    LD r2, r0, CLOCK
    SUB r1, r2
    CALL cr_base
    LD r2, r0, CR_HAY
    JNZ r2, crr_p
    JNZ r1, sal_1
    LD r1, r0, CU_L
    ADDI r1, -0x200
    JNZ r1, sal_1
    LI r1, 2
    JMP sal_x

pr_tiempo:                      ; -> r1 = pasos que hay (0 si es poco) ; si ya se uso la mitad, el reloj vuelve a cero (en las maquinas de antes de tk63 no: queda lo que queda)
    LD r1, r0, CLOCK
    LIW r2, 900000000
    SLT r1, r2
    JNZ r1, prt_1
    ST r0, r0, CLOCK
prt_1:
    LIW r1, MP_LIM-20000000
    LD r2, r0, CLOCK
    MOV r3, r2
    SLT r3, r1
    SUB r1, r2
    MUL r1, r3
    RET

pr_sigue:                       ; el problema de la sesion, hasta que salga, hasta probar todo o hasta que no quede tiempo -> r1 = 0 salio, 1 falta, 2 ya probo todo
    PUSH lr
prg_l:
    CALL pr_tiempo
    MOV r2, r1
    LI r1, 1
    JZ r2, prg_f
    MOV r1, r2
    CALL pr_uno
    PUSH r1
    CALL pr_estado
    CALL p2_escribir            ; (por si se apaga)
    LI r1, 46                   ; un punto por vuelta
    CALL putc
    POP r1
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, prg_l
prg_f:
    PUSH r1
    CALL putnl
    POP r1
    POP lr
    RET

pr_estado:                      ; r1 = lo que dio pr_uno: queda anotado en el problema PE_ACT, con por donde va
    PUSH lr
    PUSH r1
    CALL pe_anota
    LD r1, r8, 11
    ADDI r1, 1
    ST r1, r8, 11
    POP r2
    LD r1, r8, 0
    ANDI r1, 4095
    LI r3, 0x1000               ; 1 = resuelto (falta que la persona lo confirme) ; 2 = ya probo todo
    JZ r2, pes_1
    LI r3, 0
    ADDI r2, -1
    JZ r2, pes_1
    LI r3, 0x2000
pes_1:
    OR r1, r3
    ST r1, r8, 0
    SHRI r3, 12
    SEQI r3, 1
    JZ r3, sal_x
    LD r1, r0, CR_SX
    ST r1, r8, 84
    LD r1, r0, TK_HINT
    ST r1, r8, 85
    LD r1, r0, TK_H2
    ST r1, r8, 86
    LD r1, r0, TK_H3
    ST r1, r8, 87
    LI r1, CR_BE                ; la regla
    MOV r2, r8
    ADDI r2, 52
    LI r3, 32
    CALL copiar
    POP lr
    RET

pr_correc:                      ; (una correccion sin regla) lo mismo que pr_nuevo, con ese ejemplo
    LD r2, r0, PE_ACT
    SEQI r2, 0
    LI r1, 2
    SUB r1, r2                  ; 1 = problema nuevo ; 2 = ya era pendiente (que ahora tiene un ejemplo mas)
    LD r2, r0, PE_NUE
    JZ r2, prc_1
    ADDI r2, 1                  ; (otra correccion en la misma sesion: sigue siendo lo que era)
    ANDI r2, 1
    MOV r1, r2
    ADDI r1, 1
prc_1:
    ST r1, r0, PE_NUE
pr_nuevo:                       ; (sin regla) el problema queda pendiente, y sigue probando -> r1 = 0 si salio
    PUSH lr
    LD r1, r0, RT_ON            ; tk71: (con dos motores no se queda pensando: prueba de nuevo)
    JNZ r1, sal_x
    LD r1, r0, TK_K
    SLTI r1, 8
    JNZ r1, sal_x
    CALL pe_guardar
    CALL p2_escribir            ; (por si se apaga)
    CALL ct_todo                ; tk64: un tope, o un ejemplo mal escrito?
    JZ r1, prn_s
    CALL pe_guardar             ; (un ejemplo pudo cambiar)
    LI r1, str_pc1
    CALL puts
    CALL pr_sigue
    JNZ r1, sal_x
prn_s:
    ST r0, r0, PE_NUE
    POP lr
    RET

pr_aviso:                       ; (despues de decir que no encontro) queda pendiente
    PUSH lr
    LD r1, r0, PE_ACT
    JZ r1, sal_x
    LI r1, str_pc2
    CALL puts
    POP lr
    RET

pr_conf:                        ; (la persona dijo que esta bien) si hubo una correccion sin regla y despues dos que estaban bien, la correccion estaba mal escrita: se olvida
    LD r1, r0, PE_NUE
    JZ r1, prf_x
    ADDI r1, 2
    ST r1, r0, PE_NUE
    SLTI r1, 5
    JNZ r1, prf_x
    LD r1, r0, PE_NUE
    ST r0, r0, PE_NUE
    ANDI r1, 1
    JNZ r1, pe_borrar
prf_x:
    RET

pr_salir:                       ; (al salir) confirmada: ya no esta pendiente ; con regla pero sin confirmar: queda para la proxima, con los ejemplos de ahora
    PUSH lr
    LD r1, r0, PE_ACT
    JZ r1, sal_x
    LD r1, r0, PE_NUE
    JNZ r1, sal_x
    LD r1, r0, TK_CONF
    JNZ r1, prs_b
    LD r1, r0, CR_ON
    JZ r1, sal_x
    CALL pe_guardar
    LI r1, 0
    CALL pr_estado
    POP lr
    RET
prs_b:
    CALL pe_borrar
    POP lr
    RET

pr_final:                       ; (al final de la sesion) practica con los pendientes
    PUSH lr
    CALL p2_escribir
    CALL pe_contar
    JZ r1, sal_x
    CALL pr_tiempo              ; (con la maquina de antes puede no quedar nada)
    JZ r1, sal_x
    ST r0, r0, PR_Q
prf_l:
    CALL pr_vuelta
    JZ r1, sal_x
    LI r1, str_pc4
    CALL puts
    JMP prf_l

pr_vuelta:                      ; los pendientes que tienen algo que probar, de a uno ; se corta si sale -> r1 = 1, o si no queda tiempo
    PUSH lr
    ST r0, r0, PR_I
prv_l:
    LD r1, r0, PR_I
    MOV r2, r1
    SEQI r2, PE_MAX
    JNZ r2, sal_0
    CALL pr_toca
    JZ r1, prv_n
    LD r1, r0, PR_Q             ; (la primera vez, avisa)
    JNZ r1, prv_1
    LI r1, 1
    ST r1, r0, PR_Q
    LI r1, str_pc3
    CALL puts
prv_1:
    LD r1, r0, PR_I
    CALL pe_traer
    CALL pr_cual
    CALL pr_sigue
    MOV r2, r1
    LI r1, 1
    JZ r2, sal_x                ; salio
    SUB r1, r2
    JZ r1, prv_t
    LI r1, str_pc6              ; ya probo todo
    CALL puts
prv_n:
    LD r1, r0, PR_I
    ADDI r1, 1
    ST r1, r0, PR_I
    JMP prv_l
prv_t:                          ; no queda tiempo
    LI r1, str_pc5
    CALL puts
    JMP sal_0

pr_toca:                        ; r1 = problema -> r1 = 1 si tiene algo que probar: ni resuelto, ni (ya probo todo y no aprendio nada desde entonces) ; usa r2, r3, r8
    PUSH lr
    CALL pe_dir
    LD r2, r8, 0
    MOV r1, r2
    ANDI r1, 1
    SHRI r2, 12
    JZ r2, sal_x
    MOV r3, r2
    SEQI r3, 1
    JNZ r3, sal_0
    LD r2, r8, 1
    LD r3, r0, P2_VER
    SUB r2, r3
    JZ r2, sal_0
    POP lr
    RET

pr_cual:                        ; muestra cual es el problema de la sesion: "2 entradas, 14 ejemplos ; el primero: 1230 45 -> 1315"
    PUSH lr
    LI r1, str_pc7
    CALL puts
    LD r1, r0, TK_NIN
    CALL putn
    LI r1, str_pc8
    CALL puts
    LD r1, r0, TK_K
    CALL putn
    LI r1, str_pc9
    CALL puts
    ST r0, r0, CX_H
prq_l:
    LD r2, r0, CX_H
    LD r1, r2, MGEN+4
    CALL putn
    LD r2, r0, CX_H
    ADDI r2, 1
    ST r2, r0, CX_H
    LD r1, r0, TK_NIN
    SUB r1, r2
    JZ r1, prq_f
    CALL putsp
    JMP prq_l
prq_f:
    LI r1, str_pca
    CALL puts
    LD r2, r0, CX_H
    LD r1, r2, MGEN+4
    CALL putn
    LI r1, str_pcb
    CALL puts
    POP lr
    RET

pr_modo:                        ; (contesto 0) practicar: si uno ya estaba resuelto, se muestra ; si no, una vuelta por todos.  Sigue como una sesion comun
    ST r0, r0, PR_I
prm_l:                          ; alguno resuelto, sin confirmar?
    LD r1, r0, PR_I
    CALL pe_dir
    LD r1, r8, 0
    SHRI r1, 12
    SEQI r1, 1
    JNZ r1, prm_r
prm_n:
    LD r1, r0, PR_I
    ADDI r1, 1
    ST r1, r0, PR_I
    SEQI r1, PE_MAX
    JZ r1, prm_l
    ST r0, r0, PR_Q
    CALL pr_vuelta
    JNZ r1, prm_s
    LD r1, r0, PR_Q             ; ninguno tenia nada nuevo que probar
    JNZ r1, prm_f
    LI r1, str_pc6
    CALL puts
prm_f:                          ; ninguno salio: otra vez a la primera pregunta
    ST r0, r0, PE_ACT
    JMP tk_pq
prm_r:                          ; la regla guardada, otra vez instalada
    LD r1, r0, PR_I
    CALL pe_traer
    CALL tkb_ini
    CALL pe_regla
    JZ r1, prm_t
    LD r2, r0, PR_I             ; (si no sirve, a practicar de nuevo)
    MULI r2, PE_TAM
    LD r3, r2, PE_D
    ANDI r3, 4095
    ST r3, r2, PE_D
    JMP prm_n
prm_t:
    CALL pr_cual
    CALL putnl
prm_s:
    ST r0, r0, TK_CONF
    CALL tk_mostrar
    JMP tk_pr

pr_inicio:                      ; (al empezar) lo que recuerda
    PUSH lr
    LD r1, r0, LB_N
    JZ r1, pri_1
    LI r1, str_mpd
    CALL puts
    LD r1, r0, LB_N
    CALL putn
    LI r1, str_pci
    CALL puts
pri_1:
    CALL pe_contar
    JZ r1, sal_x
    PUSH r1
    LI r1, str_mpd
    CALL puts
    POP r1
    CALL putn
    LI r1, str_pcj
    CALL puts
    POP lr
    RET

cr_guardar:                     ; (al salir, regla confirmada) la regla pasa a ser un paso nuevo
    PUSH lr
    LD r1, r0, P2_VER
    PUSH r1
    CALL lb_guardar
    CALL tk_escribir
    POP r2
    LD r1, r0, P2_VER
    SUB r2, r1
    LI r1, str_rl1              ; (ya la recordaba)
    JZ r2, cgu_1
    LI r1, str_mp4
    CALL puts
    LD r1, r0, LB_N
    CALL putn
    LI r1, str_pck
cgu_1:
    CALL puts
    POP lr
    RET

; ---- mostrar ------------------------------------------------------------------------------
cr_ver:                         ; "   con estos pasos: c = 60*(a div 100) + a mod 100 ; d = c + b" y la suma final: "   y = 100*e + f"
    PUSH lr
    LI r1, CR_BE
    ST r1, r0, CX_RG
    CALL cr_vida
    ST r0, r0, CX_H
    ST r0, r0, CX_PF            ; cuantos lleva escritos
cve_l:
    LD r7, r0, CX_H
    CALL ct_ver                 ; tk64: un tope o un piso
    MOV r2, r1
    ADDI r2, -2
    JZ r2, cve_n
    JNZ r1, sal_x
    LD r3, r7, CX_OF
    LD r1, r3, 0
    CALL cp_dec
    LD r1, r0, CX_N
    ADDI r1, -1
    SUB r1, r7
    JZ r1, cve_y
    LD r1, r0, CS_KD
    MOV r2, r1
    SEQI r2, KF
    JNZ r2, cve_f
    LI r1, 0
    CALL cve_1
    LD r1, r0, CS_KD
    SLTI r1, 2
    JZ r1, cve_n
    LI r1, 1
    CALL cve_1
cve_n:
    LD r7, r0, CX_H
    ADDI r7, 1
    ST r7, r0, CX_H
    JMP cve_l
cve_f:                          ; una suma en el medio
    LI r1, 0
    CALL cve_h
    JNZ r1, cve_n
    CALL cve_s
    JMP cve_n
cve_y:
    LD r1, r0, CX_PF
    JZ r1, cve_y1
    CALL putnl
cve_y1:
    LI r1, str_crb
    CALL puts
    CALL cve_s
    CALL putnl
    POP lr
    RET

cve_h:                          ; r1 = 0 o 1, cual de las columnas que hace el paso: "c = " (con el titulo o el ; antes) -> r1 = 1 si nadie la usa
    PUSH lr
    LD r7, r0, CX_H
    LD r2, r7, CX_CO
    ADD r2, r1
    LD r1, r2, CX_US
    SEQI r1, 255
    JNZ r1, sal_x
    PUSH r2
    LD r2, r0, CX_PF
    MOV r3, r2
    ADDI r3, 1
    ST r3, r0, CX_PF
    LI r1, str_cra
    JZ r2, cvh_1
    LI r1, str_mp9
cvh_1:
    CALL puts
    POP r1
    CALL cve_c
    LI r1, str_mp7
    CALL puts
    JMP sal_0

cve_c:                          ; r1 = columna -> su letra
    ADDI r1, 97
    JMP putc
cve_i:
    LD r1, r0, CS_I
    JMP cve_c
cve_j:
    LD r1, r0, CS_J
    JMP cve_c
cve_k:
    LD r1, r0, CS_K
    JMP putn

cve_1:                          ; r1 = 0 o 1: lo que hace el paso
    PUSH lr
    PUSH r1
    CALL cve_h
    POP r2
    JNZ r1, sal_x
    LI r1, str_mp8              ; " div " o " mod "
    JZ r2, cv1_a
    LI r1, str_drm
cv1_a:
    ST r1, r0, CX_NT
    LD r1, r0, CS_KD
    LD r1, r1, cve_t
    JR r1
cve_t:      .word cv_s, cv_d, cv_j, cv_j, cv_j, cv_z, 0, cv_n, cv_r, cv_lj
cv_s:                           ; "(a + 59) div 60"
    LD r1, r0, CS_C
    JZ r1, cvs_1
    LI r1, 40
    CALL putc
    CALL cve_i
    LI r1, str_drp
    CALL puts
    LD r1, r0, CS_C
    CALL putn
    LI r1, 41
    CALL putc
    JMP cvs_2
cvs_1:
    CALL cve_i
cvs_2:
    LD r1, r0, CX_NT
    CALL puts
    CALL cve_k
    JMP sal_0
cv_d:                           ; "a div b" ; "(a + b - 1) div b"
    LD r1, r0, CS_C
    JZ r1, cvd_1
    LI r1, 40
    CALL putc
    CALL cve_i
    LI r1, str_drp
    CALL puts
    CALL cve_j
    LI r1, str_crc
    CALL puts
    JMP cvd_2
cvd_1:
    CALL cve_i
cvd_2:
    LD r1, r0, CX_NT
    CALL puts
    CALL cve_j
    JMP sal_0
cv_j:                           ; "a + b", "a - b", "b - a", "a*b", "max(a, b)", "dist(a, b)"
    LD r2, r0, CS_C
    MOV r1, r2
    SLTI r1, 4
    JZ r1, cvj_f
    MOV r1, r2
    SEQI r1, 2
    JZ r1, cvj_1
    LD r1, r0, CS_I             ; (al reves)
    LD r3, r0, CS_J
    ST r3, r0, CS_I
    ST r1, r0, CS_J
cvj_1:
    CALL cve_i
    LD r2, r0, CS_C
    LD r1, r2, cvj_t
    CALL puts
    CALL cve_j
    JMP sal_0
cvj_f:
    LD r1, r2, cvj_t
    CALL puts
    CALL cve_i
    LI r1, str_crd
    CALL puts
    CALL cve_j
cvj_p:
    LI r1, 41
    CALL putc
    JMP sal_0
cvj_t:      .word str_drp, str_drn, str_drn, str_drt, str_cre, str_crf
cv_z:                           ; "1 si a mod 6 = 0, si no 0"
    LI r1, str_crg
    CALL puts
    CALL cve_i
    LI r1, str_drm
    CALL puts
    CALL cve_k
    LI r1, str_mp7
    CALL puts
    LD r1, r0, CS_C
    CALL putn
    LI r1, str_crh
    CALL puts
    JMP sal_0
cv_n:                           ; "max(a, 40)"
    LI r1, str_cre
    CALL puts
    CALL cve_i
    LI r1, str_crd
    CALL puts
    CALL cve_k
    JMP cvj_p
cv_r:                           ; "60*(a div 100) + a mod 100"
    LD r1, r0, CS_C
    CALL putn
    LI r1, str_cri
    CALL puts
    CALL cve_i
    LI r1, str_mp8
    CALL puts
    CALL cve_k
    LI r1, str_crj
    CALL puts
    CALL cve_i
    LI r1, str_drm
    CALL puts
    CALL cve_k
    JMP sal_0
cv_lj:                           ; "60*a + b"
    CALL cve_k
    LI r1, str_drt
    CALL puts
    CALL cve_i
    LI r1, str_drp
    CALL puts
    CALL cve_j
    JMP sal_0

cve_s:                          ; la suma del paso CX_H: "100*e + f - 3"
    PUSH lr
    LD r7, r0, CX_H
    LD r3, r7, CX_OF
    LD r1, r3, 0
    ANDI r1, 1023
    ST r1, r0, CX_NT
    ADDI r3, 1
    ST r3, r0, CX_PT
    ST r0, r0, CX_O1            ; terminos escritos
cvs_l:
    LD r1, r0, CX_NT
    JZ r1, cvs_k
    ADDI r1, -1
    ST r1, r0, CX_NT
    LD r3, r0, CX_PT
    LD r1, r3, 0
    ADDI r3, 1
    ST r3, r0, CX_PT
    ST r1, r0, CX_O2
    CALL cvs_g
    LD r1, r0, CX_O2
    SHLI r1, 5
    SHRI r1, 5
    MOV r2, r1
    SEQI r2, 1
    JNZ r2, cvs_c
    CALL putn
    LI r1, str_drt
    CALL puts
cvs_c:
    LD r1, r0, CX_O2
    SHRI r1, 28
    CALL cve_c
    JMP cvs_l
cvs_k:                          ; la constante
    LD r3, r0, CX_PT
    LD r1, r3, 0
    JZ r1, sal_x
    CALL cr_abs
    SHLI r2, 27
    OR r1, r2
    ST r1, r0, CX_O2
    CALL cvs_g
    LD r1, r0, CX_O2
    SHLI r1, 5
    SHRI r1, 5
    CALL putn
    POP lr
    RET
cvs_g:                          ; el signo de CX_O2: " + ", " - " ; en el primero, nada o "-"
    LD r2, r0, CX_O2
    SHRI r2, 27
    ANDI r2, 1
    LD r3, r0, CX_O1
    LI r1, 1
    ST r1, r0, CX_O1
    JNZ r3, cvg_1
    JZ r2, cvg_f
    LI r1, 45
    JMP putc
cvg_1:
    LI r1, str_drp
    JZ r2, cvg_2
    LI r1, str_drn
cvg_2:
    JMP puts
cvg_f:
    RET

str_cra:    .str "   con estos pasos: "
str_crb:    .str "   y = "
str_crc:    .str " - 1)"
str_crd:    .str ", "
str_cre:    .str "max("
str_crf:    .str "distancia("
str_crg:    .str "1 si "
str_crh:    .str ", si no 0"
str_cri:    .str "*("
str_crj:    .str ") + "
str_pci:    .str " regla(s) para usar como paso de otras.\n"
str_pcj:    .str " problema(s) pendiente(s): contesta 0 y practico con eso.\n"
str_pck:    .str " regla(s) para usar como paso de otras]\n"
str_pc1:    .str "(no me sale: lo guardo como pendiente y sigo probando ; podes apagar cuando quieras) "
str_pc2:    .str "[queda pendiente: vuelvo a probar cuando aprenda algo nuevo, o si lo escribis con mas ejemplos]\n"
str_pcn:    .str "No tengo problemas pendientes. "
str_pc3:    .str "Practico con lo pendiente (podes apagar cuando quieras).\n"
str_pc4:    .str "   me salio: la proxima vez contesta 0 a la primera pregunta y te lo muestro.\n"
str_pc5:    .str "   todavia no me sale: sigo la proxima vez.\n"
str_pc6:    .str "   ya probe todo lo que se: vuelvo a probar cuando aprenda algo nuevo.\n"
str_pc7:    .str " - un problema de "
str_pc8:    .str " entrada(s), "
str_pc9:    .str " ejemplos (el primero: "
str_pca:    .str " -> "
str_pcb:    .str ")\n   "

; esqueletos: hasta 6 pasos de 5 bits (el primero en los bits bajos) ; bit 30: cada columna se usa en un solo paso ; bit 31: sin pasos
cr_lis:     .word cre_p1, cre_p2, cre_p3, cre_l1, cre_l2, cre_l3, cre_s1, cre_s2, cre_s3     ; por etapa y entradas
cre_p1:
    .word 0x00000018, 0x000001D8, 0x00000058, 0x00000138, 0x00000198, 0x000001F8, 0x000001D9, 0x00000139   ; P PM PSay PS=0 PD PX QM QS=0
    .word 0x00000039, 0x00000318, 0x400025B9, 0x400005B9, 0x400025B8, 0x400005B8, 0x00000303, 0x000039D8   ; QSa0 PP tQJS=0 tQJSa0 tPJS=0 tPJSa0 SaxP PMM
    .word 0x000039D9   ; QMM
    .word 0
cre_p2:
    .word 0x00000018, 0x000001D8, 0x00000138, 0x00000198, 0x000001F8, 0x0000030D, 0x000001D9, 0x00000139   ; P PM PS=0 PD PX JP QM QS=0
    .word 0x00000058, 0x00000039, 0x4000030C, 0x400029B9, 0x400029B8, 0x400031B8, 0x40003998, 0x40000199   ; PSay QSa0 tDP tQJS=y tPJS=y tPJD tPDM tQD
    .word 0x400031B9, 0x00000318, 0x400061B8, 0x000039D8, 0x000039D9, 0x400005B8, 0x400005B9, 0x400535B9   ; tQJD PP tPJP PMM QMM tPJSa0 tQJSa0 tQJJS=y
    .word 0x40003858, 0x400729B8, 0x40003839, 0x400729B9, 0x00004A38, 0x00004A39   ; tPSayM tPJS=yM tQSa0M tQJS=yM PzW QzW
    .word 0
cre_p3:
    .word 0x00000018, 0x000001D8, 0x00000138, 0x00000198, 0x000001F8, 0x0000030D, 0x000061AD, 0x000001D9   ; P PM PS=0 PD PX JP JJP QM
    .word 0x00000139, 0x00000058, 0x00000039, 0x400029B9, 0x400535B9, 0x400029B8, 0x400031B8, 0x40003998   ; QS=0 PSay QSa0 tQJS=y tQJJS=y tPJS=y tPJD tPDM
    .word 0x400031B9, 0x40003999, 0x400535B8, 0x00000318, 0x400061B8, 0x400005B8, 0x400005B9, 0x000039D8   ; tQJD tQDM tPJJS=y PP tPJP tPJSa0 tQJSa0 PMM
    .word 0x000039D9, 0x40003858, 0x400729B8, 0x40003839, 0x400729B9, 0x400535D8, 0x00004A38, 0x00004A39   ; QMM tPSayM tPJS=yM tQSa0M tQJS=yM tPMJS=y PzW QzW
    .word 0x000945D8   ; PMzW
    .word 0
cre_l1:
    .word 0x00000004, 0x00000063, 0x00000084, 0x00000DA3, 0x00000094, 0x40000421, 0x40008421, 0x000039C3   ; Sac SaxSax SacSac SaxJSax RpSac tSa0Sa0Sa0 tSa0Sa0Sa0Sa0 SaxMM
    .word 0x00073821   ; Sa0Sa0MM
    .word 0
cre_l2:
    .word 0x00000004, 0x00000063, 0x4000008D, 0x000039C3, 0x400011B4, 0x400236B4, 0x40000DA3, 0x40000C6D   ; Sac SaxSax tJSac SaxMM tRpJSac tRpR=JSac tSaxJSax tJSaxSax
    .word 0x40003863, 0x40000DAD, 0x40000076, 0x4000386C   ; tSaxSaxM tJJSax tLaSax tDSaxM
    .word 0
cre_l3:
    .word 0x000001C3, 0x00000121, 0x4000386D, 0x40000DAD, 0x40070DAD, 0x4001B5B4, 0x4036B6B4, 0x40E1B6B4   ; SaxM Sa0S=0 tJSaxM tJJSax tJJSaxM tRpJJSax tRpR=JJSax tRpR=JSaxM
    .word 0x400039C3, 0x40070DA1, 0x4001B5B6, 0x4000058D   ; tSaxMM tSa0JSaxM tLaJJSax tJDSa0
    .word 0
cre_s1:
    .word 0x80000000, 0x0000000E, 0x000001CE, 0x00000003, 0x00000011, 0x00000250, 0x000001C3, 0x00000007   ; - M MM Sax z ZW SaxM Sdx
    .word 0x00000021, 0x00000013, 0x000039C3, 0x00004A23, 0x00000074, 0x00000174, 0x40000063, 0x00000263   ; Sa0Sa0 N SaxMM SaxzW RpSax RpS=c tSaxSax SaxN
    .word 0x00000008, 0x000001C6, 0x00000063, 0x40000421, 0x400005C3, 0x40003A63, 0x00003821, 0x40000DA3   ; Sbc SbxM SaxSax tSa0Sa0Sa0 tSaxMSa0 tSaxNM Sa0Sa0M tSaxJSax
    .word 0x00000421, 0x400000C6, 0x40004C63, 0x40000474, 0x400019A3, 0x00E73921, 0x000000C6, 0x4000B421   ; Sa0Sa0Sa0 tSbxSbx tSaxSaxN tRpSaxSa0 tSaxJSbx Sa0S=0MMM SbxSbx tSa0Sa0JSa0
    .word 0x40008421, 0x40000C63, 0x00073821, 0x4016B421, 0x00070421   ; tSa0Sa0Sa0Sa0 tSaxSaxSax Sa0Sa0MM tSa0Sa0JJSa0 Sa0Sa0Sa0M
    .word 0
cre_s2:
    .word 0x80000000, 0x0000000E, 0x00000003, 0x0000000C, 0x0000000F, 0x00000011, 0x000001CE, 0x00000251   ; - M Sax D X z MM zW
    .word 0x00004A2E, 0x000001C3, 0x000001CC, 0x000001CF, 0x0000006D, 0x0000018D, 0x00000007, 0x00000121   ; MzW SaxM DM XM JSax JD Sdx Sa0S=0
    .word 0x00000250, 0x00004A2D, 0x00000243, 0x000039CC, 0x0000006F, 0x40003942, 0x0000006C, 0x00000183   ; ZW JzW SaxW DMM XSax tSayS=yM DSax SaxD
    .word 0x00000021, 0x4000058D, 0x400005AC, 0x40003A6D, 0x4000386F, 0x400029B4, 0x400536B4, 0x40002AD4   ; Sa0Sa0 tJDSa0 tDJSa0 tJNM tXSaxM tRpJS=y tRpR=JS=y tRpLaS=y
    .word 0x00003D21, 0x00003921, 0x000000CD, 0x00000076, 0x400636B4, 0x400031B4, 0x4000386D, 0x000001C6   ; Sa0S=0X Sa0S=0M JSbx LaSax tRpR=JD tRpJD tJSaxM SbxM
    .word 0x40000063, 0x000039C3, 0x00000008, 0x00000174, 0x00000176, 0x00000037, 0x400031A3, 0x0000042D   ; tSaxSax SaxMM Sbc RpS=c LaS=c LbSa0 tSaxJD JSa0Sa0
    .word 0x4005B6B4, 0x000000CF, 0x4000010D, 0x00000063, 0x40003876, 0x40003983, 0x40000C6D, 0x4000B521   ; tRpR=JS=c XSbx tJSbc SaxSax tLaSaxM tSaxDM tJSaxSax tSa0S=0JSa0
    .word 0x00073921, 0x000005A1, 0x00003821, 0x40000421, 0x40000DA3, 0x4007386D, 0x00002DB4, 0x400000C6   ; Sa0S=0MM Sa0JSa0 Sa0Sa0M tSa0Sa0Sa0 tSaxJSax tJSaxMM RpJS=c tSbxSbx
    .word 0x40003A63, 0x40003863, 0x4000B5A3, 0x400019A3, 0x40000DA6   ; tSaxNM tSaxSaxM tSaxJJSa0 tSaxJSbx tSbxJSax
    .word 0
cre_s3:
    .word 0x80000000, 0x0000000E, 0x00000003, 0x0000000C, 0x0000000F, 0x00000011, 0x000001CE, 0x00000251   ; - M Sax D X z MM zW
    .word 0x00004A2E, 0x000001C2, 0x000001CC, 0x0000004D, 0x0000018D, 0x000945CE, 0x00004A2D, 0x00000250   ; MzW SayM DM JSay JD MMzW JzW ZW
    .word 0x00000007, 0x000039CC, 0x00000121, 0x00002521, 0x00000021, 0x400945AD, 0x4000486D, 0x400039EF   ; Sdx DMM Sa0S=0 Sa0S=0S=0 Sa0Sa0 tJJzW tJSaxW tXXM
    .word 0x400039AF, 0x400005AF, 0x400029B6, 0x4000398D, 0x400535B6, 0x000031AD, 0x40000DAD, 0x52D6D6B4   ; tXJM tXJSa0 tLaJS=y tJDM tLaJJS=y JJD tJJSax tRpR=R=JJS=0
    .word 0x400039B4, 0x400736B4, 0x400039C2, 0x40003A6D, 0x400029B4, 0x400536B4, 0x4000386D, 0x400031B6   ; tRpJM tRpR=JM tSayMM tJNM tRpJS=y tRpR=JS=y tJSaxM tLaJD
    .word 0x000000CD, 0x000001C6, 0x400729B6, 0x4000B5AD, 0x400005AC, 0x400031A1, 0x400031B4, 0x400019AD   ; JSbx SbxM tLaJS=yM tJJJSa0 tDJSa0 tSa0JD tRpJD tJJSbx
    .word 0x400535B4, 0x40A6B6B4, 0x000039C3, 0x400636B4, 0x40073921, 0x40070DAD, 0x400729B4, 0x40E536B4   ; tRpJJS=y tRpR=JJS=y SaxMM tRpR=JD tSa0S=0MM tJJSaxM tRpJS=yM tRpR=JS=yM
    .word 0x40002AD4, 0x4000386C, 0x4000B58D, 0x400535A1, 0x40063521, 0x400729A1, 0x4000B5AC, 0x00003821   ; tRpLaS=y tDSaxM tJDJSa0 tSa0JJS=y tSa0S=0JD tSa0JS=yM tDJJSa0 Sa0Sa0M
    .word 0x40073942, 0x0000044D, 0x000005A1, 0x400635B4, 0x40C6B6B4, 0x40008DAD, 0x40000DA3   ; tSayS=yMM JSaySa0 Sa0JSa0 tRpJJD tRpR=JJD tJJSaxSa0 tSaxJSax
    .word 0
fin_bloque2:
.tope 0x7F00                    ; (tk66) la pila
.endif
