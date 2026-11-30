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
.equ MAX_GEN,         1000         ; misiones que el sistema inventa por su cuenta después de las fijas (0 = ninguna)
.equ LIM_PASOS,        1800000000   ; el kernel guarda y se apaga solo al llegar a este cómputo (la máquina corta a los 2.000 millones)
.equ PESO_MAX,         20           ; tope del peso de un tipo de retoque (evita que uno monopolice)
.equ SEC2,            0x5000       ; 132 segundos pasos ya verificados (8 palabras cada uno)
.equ NSEG,            132
.equ PRESUP_GEN,      3000         ; ciclos máximos por misión inventada
.equ NTOT,            NMIS+MAX_GEN
.equ PRESUPUESTO,     6000         ; ciclos máximos por acertijo; si se agotan queda pendiente y se sigue con el siguiente
.equ MIS_VORAZ,      8            ; desde esta misión (los acertijos) se usa la reconstrucción voraz
.equ NMIS,          21           ; misiones y acertijos definidos
.equ MIS_INICIO,    0            ; por cuál empieza un sistema nuevo (8 = directo a los acertijos de arreglos)
.equ GREEDY_TRIES,   5            ; intentos voraces por reconstrucción (se queda el mejor)
.equ GREEDY_REINICIO, 1           ; 1 = tras un reinicio por estancamiento en una misión de VARIAS entradas se reconstruye de forma voraz
.equ GREEDY_INICIO,  1            ; 1 = al empezar una misión de VARIAS entradas se prueba la reconstrucción voraz desde cero
.equ ME,            96           ; palabras por misión en la tabla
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
.equ MAGIC,         0x53595334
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
.equ P_GOK,     PERS+248         ; ... y resueltas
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
.equ V_GCV,     VARS+94
.equ V_EJ,      VARS+75
.equ V_EW,      VARS+76
.equ V_EWE,     VARS+77
.equ V_EBW,     VARS+66          ; 8 palabras: el mejor candidato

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

; =====================================================================
;  PROGRAMA PRINCIPAL
; =====================================================================
.org 256
main:
    LI sp, 0x8000
    LI r1, str_banner
    CALL puts
    CALL autotest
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
    LD r2, r0, P_MIS
    SLTI r2, MIS_VORAZ
    JNZ r2, bu_ev               ; las misiones originales no tienen presupuesto
    LD r2, r0, P_MIS
    SLTI r2, NMIS
    JZ r2, bu_g
    SLTI r1, PRESUPUESTO
    JMP bu_c
bu_g:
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
    SLT r2, r7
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
    JMP v_e8                    ; cae dentro del bucle: prohibido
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

.equ N_TESTS, 22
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

; =====================================================================
;  EVALUADOR: error total de la cadena de módulos en la misión actual
; =====================================================================
; Aptitud = error absoluto + 3 * error de FORMA.  El error de forma mide cuánto
; se parece la curva de salida a la esperada ignorando un desfase constante
; (se resta la diferencia del primer ejemplo). Así el sistema primero aprende
; la forma y luego la corrige con un módulo de ajuste.
base_mision:                    ; -> r1 = dirección de la misión actual (tabla fija, o la misión inventada)
    LD r1, r0, P_MIS
    MOV r2, r1
    SLTI r2, NMIS
    JZ r2, bm_g
    MULI r1, ME
    ADDI r1, MISIONES
    RET
bm_g:
    LI r1, MGEN
    RET

evaluar:                        ; -> r1 = aptitud sobre los ejemplos de ENTRENAMIENTO (0 = los resuelve todos)
    PUSH lr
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
    LD r1, r0, P_MIS
    SLTI r1, MIS_VORAZ
    SEQI r1, 0
    RET

voraz_multi:                    ; varios intentos de construcción voraz desde cero; deja instalada la mejor cadena
    PUSH lr
    LIW r1, 0x7FFFFFFF
    ST r1, r0, V_VBEST
    LI r1, 0
    ST r1, r0, V_VI
vm_l:
    LI r2, 0
    LI r3, NSLOT
vm_c:
    ADDI r3, -1
    ST r2, r3, P_EST
    JNZ r3, vm_c
    CALL construir_voraz
    CALL evaluar
    JNZ r1, vm_ok
    CALL validar_prueba         ; entrenamiento perfecto: ¿generaliza o memorizó?
    JNZ r1, vm_n                ; memorizó: este intento no sirve
    LI r1, 0
vm_ok:
    LD r2, r0, V_VBEST
    MOV r3, r1
    SLT r3, r2
    JZ r3, vm_n
    ST r1, r0, V_VBEST
    LI r1, P_EST
    LI r2, BESTG
    LI r3, 160
    CALL copiar
    LD r1, r0, V_VBEST
    JZ r1, vm_f                 ; error 0: no hace falta seguir
vm_n:
    LD r1, r0, V_VI
    ADDI r1, 1
    ST r1, r0, V_VI
    SLTI r1, GREEDY_TRIES
    JNZ r1, vm_l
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
    LI r1, BESTG
    LI r2, P_EST
    LI r3, 160
    CALL copiar                 ; si no, vuelve la cadena voraz
vm_g:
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
    LI r1, 15
    ST r1, r0, V_KIND
    LI r1, 0
    ST r1, r0, V_DOS
    ST r1, r0, V_ES
bp_s:
    LI r1, 0
    ST r1, r0, V_EO
bp_o:
    LI r1, 0
    ST r1, r0, V_EP2
bp_p:
    LD r1, r0, V_PA
    ST r1, r0, V_SLOT
    CALL cand_cadena            ; primer paso A
    CALL aplicar                ; con verificación
    JNZ r1, bp_nx
    LI r1, 0
    ST r1, r0, V_PJ2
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
    SLTI r1, NSEG
    JNZ r1, bp_j
    LD r2, r0, V_PB
    LI r1, 0
    ST r1, r2, P_EST            ; se apaga B
    CALL revertir               ; y se deshace A
bp_nx:
    LD r1, r0, V_EP2
    ADDI r1, 1
    ST r1, r0, V_EP2
    SLTI r1, 12
    JNZ r1, bp_p
    LD r1, r0, V_EO
    ADDI r1, 1
    ST r1, r0, V_EO
    SLTI r1, 11
    JNZ r1, bp_o
    LD r1, r0, V_ES
    ADDI r1, 1
    ST r1, r0, V_ES
    LD r2, r0, V_EN
    SLT r1, r2
    JNZ r1, bp_s
bpr_f:
    POP lr
    RET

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
    SHLI r2, 3
    ADDI r2, TOPW
    LI r1, PRO_W
    LI r3, 8
    CALL copiar
pcd_f:
    POP lr
    RET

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
    SHLI r1, 3
    ADDI r1, TOPW
    LI r2, V_EBW
    LI r3, 8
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

mejor_extension:                ; prueba TODAS las extensiones simples y deja una de las mejores en V_EBW
    PUSH lr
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
    ST r1, r0, V_EO
    SLTI r1, 11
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
    LI r5, PRO_W+3              ; cadena: su ST es la palabra 3
    JMP lcb_s
lcb_se:
    LI r5, PRO_W+6              ; selector: palabra 6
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
    CALL generar_mision
pg_f:
    POP lr
    RET

gen_resultado:                  ; r1 = 1 si la misión actual se resolvió, 0 si no. Solo para las inventadas: ajusta la dificultad
    LD r2, r0, P_MIS
    SLTI r2, NMIS
    JNZ r2, gr_f
    ST r1, r0, V_TMP
    LD r3, r0, P_NIVEL
    LD r2, r3, P_GTRY
    ADDI r2, 1
    ST r2, r3, P_GTRY
    LD r1, r0, V_TMP
    JZ r1, gr_no
    LD r2, r3, P_GOK
    ADDI r2, 1
    ST r2, r3, P_GOK
    LD r2, r0, P_RACHA
    ADDI r2, 1
    ST r2, r0, P_RACHA
    SLTI r2, 2
    JNZ r2, gr_f                ; hacen falta 2 aciertos seguidos para subir de nivel
    LI r2, 0
    ST r2, r0, P_RACHA
    MOV r2, r3
    SLTI r2, 3
    JZ r2, gr_f                 ; ya está en el nivel máximo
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
    LI r1, 15
    ST r1, r0, V_KIND
    LI r1, 0
    ST r1, r0, V_DOS
    ST r1, r0, V_GI
gm_m:                           ; ---- módulo i de la receta
    LD r1, r0, V_GI
    ST r1, r0, V_SLOT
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
    LI r1, P_EST
    LI r2, SAVEC
    LI r3, 160
    CALL copiar                 ; se guarda la cadena heredada completa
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
    CALL fijar_record           ; y la cadena consolidada pasa a ser el estado a conservar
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
    ST r1, r0, V_TMP
    LD r2, r1, P_NC
    SEQI r2, 10
    JNZ r2, imprimir_bucle
    LD r2, r1, P_NC
    SEQI r2, 8
    JNZ r2, imprimir_sel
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

put_prefijo:                    ; "   slot N: "  (o la pieza de la biblioteca que está en el slot de pruebas 8)
    PUSH lr
    LD r1, r0, V_TMP
    SEQI r1, 8
    JNZ r1, pp_p
    LI r1, str_slot
    CALL puts
    LD r1, r0, V_TMP
    CALL putn
    LI r1, str_dp
    CALL puts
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
pp_f:
    POP lr
    RET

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
    SLTI r1, 4
    JNZ r1, irg_l
    CALL putnl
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

; =====================================================================
;  DATOS
; =====================================================================
ALUOPS:     .word OP_ADD, OP_SUB, OP_MUL, OP_XOR, OP_AND, OP_OR, OP_SHL, OP_SHR, OP_MOD, OP_DIV, OP_SLT, OP_SEQ
ALUNOMBRES: .word s_add, s_sub, s_mul, s_xor, s_and, s_or, s_shl, s_shr, s_mod, s_div, s_slt, s_seq
KNOMBRES:   .word k_0, k_1, k_2, k_3, k_4, k_5, k_6, k_7, k_8, k_9, k_10, k_11, k_12, k_13, k_14, k_15
MOTIVOS:    .word m_1, m_2, m_3, m_4, m_5, m_6, m_7, m_8

; misión: nombre, nº de entradas, ejemplos de ENTRENAMIENTO, ejemplos de PRUEBA, y los ejemplos (entradas..., salida).
; El sistema busca con el entrenamiento y solo cuenta una solución si también acierta la prueba.
MISIONES:
    .word mi_0, 1, 5, 2
    .word 1,10,2,13,3,16,4,19,5,22,6,25
    .word 7,28,0,0,0,0,0,0,0,0,0,0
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
    .word 0,0,0,0,0,0,0,0
    .word mi_2, 1, 5, 2
    .word 1,2,2,8,3,18,4,32,5,50,6,72
    .word 7,98,0,0,0,0,0,0,0,0,0,0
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
    .word 0,0,0,0,0,0,0,0
    .word mi_4, 1, 5, 2
    .word 1,1,2,2,3,6,4,24,5,120,6,720
    .word 7,5040,0,0,0,0,0,0,0,0,0,0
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
    .word 0,0,0,0,0,0,0,0
    .word mi_6, 1, 5, 2
    .word 1,2,2,4,3,12,4,48,5,240,6,1440
    .word 7,10080,0,0,0,0,0,0,0,0,0,0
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
    .word 0,0,0,0,0,0,0,0
    .word mi_8, 2, 10, 6
    .word 17,2,19,20,15,35,5,16,21,0,11,11
    .word 12,18,30,7,2,9,12,12,24,3,1,4
    .word 3,6,9,12,3,15,13,1,14,19,0,19
    .word 17,16,33,2,6,8,6,0,6,7,20,27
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
    .word 0,0,0,0,0,0,0,0
    .word mi_10, 2, 10, 6
    .word 0,10,10,19,7,19,11,7,11,17,16,17
    .word 19,9,19,5,8,8,10,9,10,11,2,11
    .word 17,4,17,8,17,17,8,18,18,20,4,20
    .word 0,11,11,19,17,19,18,17,18,17,18,18
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_11, 4, 12, 6
    .word 2,8,6,5,21,8,3,4,9,24,0,8
    .word 9,6,23,0,3,3,3,9,3,2,7,9
    .word 21,2,4,8,0,14,1,9,6,3,19,2
    .word 2,3,5,12,4,2,5,5,16,2,6,3
    .word 9,20,7,2,1,8,18,2,3,6,5,16
    .word 9,8,3,0,20,5,8,5,5,23,8,7
    .word 5,4,24,1,2,4,8,15,7,9,6,9
    .word 31,9,6,5,5,25,0,0
    .word mi_12, 3, 12, 6
    .word 3,20,7,20,19,4,8,19,3,10,7,10
    .word 4,15,20,20,5,16,20,20,2,3,5,5
    .word 8,11,19,19,1,0,18,18,3,18,19,19
    .word 10,9,7,10,8,19,8,19,6,20,1,20
    .word 20,12,17,20,18,13,9,18,17,8,10,17
    .word 6,8,14,14,20,20,1,20,11,0,17,17
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_13, 3, 12, 6
    .word 9,13,17,21,8,10,12,14,1,5,9,13
    .word 6,9,12,15,6,7,8,9,1,4,7,10
    .word 1,2,3,4,8,12,16,20,7,12,17,22
    .word 5,6,7,8,4,5,6,7,5,8,11,14
    .word 8,9,10,11,2,7,12,17,7,10,13,16
    .word 4,7,10,13,0,5,10,15,0,1,2,3
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_14, 2, 10, 6
    .word 4,4,16,6,0,0,2,5,10,8,5,40
    .word 9,5,45,2,2,4,2,9,18,3,4,12
    .word 0,7,0,7,7,49,2,3,6,3,9,27
    .word 1,6,6,4,2,8,1,4,4,4,3,12
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_15, 3, 10, 6
    .word 1,3,9,27,5,20,80,320,2,6,18,54
    .word 6,24,96,384,6,12,24,48,2,4,8,16
    .word 5,10,20,40,3,9,27,81,1,2,4,8
    .word 3,6,12,24,2,8,32,128,4,16,64,256
    .word 1,4,16,64,6,18,54,162,4,12,36,108
    .word 3,12,48,192,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_16, 1, 10, 6
    .word 6,0,19,1,7,1,9,1,17,1,10,0
    .word 25,1,20,0,5,1,18,0,14,0,30,0
    .word 11,1,13,1,1,1,21,1,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_17, 4, 12, 6
    .word 9,6,2,8,1,6,0,7,9,2,0,7
    .word 8,8,1,9,1,2,1,3,4,2,4,4
    .word 0,6,4,1,2,1,8,3,2,5,2,7
    .word 1,7,6,3,7,1,0,3,3,1,7,9
    .word 1,4,3,0,5,6,2,4,0,0,7,1
    .word 8,0,7,0,1,7,1,9,2,3,0,3
    .word 7,6,2,7,8,9,2,2,7,1,1,3
    .word 4,0,4,3,6,1,0,0
    .word mi_18, 2, 10, 6
    .word 1,3,1,5,0,0,3,0,0,2,4,1
    .word 4,4,1,4,1,0,1,0,0,4,0,0
    .word 1,1,1,4,3,0,4,2,0,1,5,1
    .word 4,5,1,0,5,1,0,1,1,2,1,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0
    .word mi_19, 4, 12, 6
    .word 4,3,3,0,0,1,3,3,5,1,1,2
    .word 5,5,1,1,1,4,1,0,3,1,3,0
    .word 0,5,1,1,0,0,5,5,2,1,0,0
    .word 4,1,3,0,0,2,3,3,1,3,1,1
    .word 1,0,1,4,5,5,1,2,2,3,3,1
    .word 0,0,1,1,1,0,2,0,4,0,4,1
    .word 5,5,0,0,0,3,5,1,5,1,4,3
    .word 0,0,3,3,4,1,0,0
    .word mi_20, 1, 5, 2
    .word 1,0,2,2,3,2,4,6,5,6,6,12
    .word 7,12,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0,0,0,0,0
    .word 0,0,0,0,0,0,0,0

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
str_banner: .str "=== SISTEMA AUTÓNOMO (todo corre dentro de la máquina) ===\n"
str_at:     .str "-- autotest del verificador --\n"
str_ok:     .str "  [ok]    "
str_fallo:  .str "  [FALLO] "
str_flecha: .str " -> "
str_acept:  .str "aceptado"
str_rech:   .str "rechazado: "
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
str_gres:   .str "  misiones inventadas (resueltas/intentadas): "
str_niv:    .str "nivel "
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
