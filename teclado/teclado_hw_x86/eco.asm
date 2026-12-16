; Prueba de teclado: escribe en pantalla lo que se teclea. 'q' apaga.
.equ CON_OUT, 0xFF10
.equ POWER,   0xFF20
.equ KEY,     0xFF41            ; KEY_WAIT: espera sin gastar pasos
    LI r15, 0x8000
    LI r2, msg
    CALL puts
bucle:
    LD r1, r0, KEY
    JZ r1, fin                ; 0 = se cerró la entrada
    MOV r2, r1
    SEQI r2, 113              ; 'q'
    JNZ r2, fin
    ST r1, r0, CON_OUT        ; eco
    JMP bucle
fin:
    LI r2, msgfin
    CALL puts
    LI r1, 1
    ST r1, r0, POWER
    HALT
puts:                         ; r2 = dirección de texto terminado en 0
    LD r1, r2, 0
    JZ r1, puts_f
    ST r1, r0, CON_OUT
    ADDI r2, 1
    JMP puts
puts_f:
    RET
msg:    .str "Teclado listo. Escribi algo (q = salir):\n"
msgfin: .str "\n[FIN]\n"
