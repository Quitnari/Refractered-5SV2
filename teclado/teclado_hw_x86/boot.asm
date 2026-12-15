; Sector de arranque (BIOS, modo real) + puente para usar la BIOS (INT 13h) desde modo protegido.
; Toda la E/S de disco usa el MISMO dispositivo del que se arrancó (DL de la BIOS): nunca toca otros discos.
BITS 16
ORG 0x7C00
DAP    equ 0x7100          ; paquete de direcciones de disco (16 bytes)
OPB    equ 0x7110          ; 0x42 leer / 0x43 escribir
STAT   equ 0x7111          ; 0 = bien
ESPSAV equ 0x7114
ENTRY  equ 0x7120          ; dirección de bios_io para el código en C
DPTR   equ 0x7124          ; dirección de diskrw (para la segunda etapa)
start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7000
    sti                         ; la BIOS (sobre todo USB) necesita interrupciones activas
    mov [drive], dl
    mov ax, 0x2401              ; A20 por la BIOS (si existe)
    int 0x15
    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al
%ifndef NOEXT
    cmp byte [drive], 0x80      ; extensiones LBA solo en discos duros
    jb .noext
    mov ah, 0x41
    mov bx, 0x55AA
    mov dl, [drive]
    int 0x13
    jc .noext
    cmp bx, 0xAA55
    jne .noext
    test cx, 1
    jz .noext
    mov byte [extok], 1
.noext:
%endif
    mov ah, 0x08                ; geometría (para el método viejo CHS)
    mov dl, [drive]
    xor di, di
    mov es, di
    int 0x13
    jc .nogeo
    mov al, cl
    and al, 63
    jz .nogeo
    mov [spt], al
    inc dh
    mov [nheads], dh
.nogeo:
    xor ax, ax
    mov es, ax
    mov si, dap0
    mov ah, 0x42
    call diskrw
    jc fallo
    mov word [DPTR], diskrw
    jmp 0x0000:0x8000           ; segunda etapa (en modo real)
fallo:
    mov si, msg
    call puts
    mov al, [errc]
    call hexb
    mov si, msg2
    call puts
    mov al, [drive]
    call hexb
    mov si, msg3
    call puts
    mov al, [extok]
    call hexn
.h: hlt
    jmp .h
puts:
    lodsb
    test al, al
    jz .r
    mov ah, 0x0E
    int 0x10
    jmp puts
.r: ret
hexb:
    push ax
    shr al, 4
    call hexn
    pop ax
    and al, 15
hexn:
    add al, '0'
    cmp al, '9'
    jbe .p
    add al, 7
.p: mov ah, 0x0E
    int 0x10
    ret

; diskrw: SI -> paquete (DAP), AH = 0x42 leer / 0x43 escribir. CF = 1 si falla. Reintenta 3 veces.
diskrw:
    mov [opv], ah
    mov [dapp], si
    mov byte [tries], 3
.try:
    cmp byte [extok], 0
    je .chs
    mov si, [dapp]
    mov ah, [opv]
    xor al, al
    mov dl, [drive]
    int 0x13
    jnc .done
    mov [errc], ah
    jmp .fail
.chs:
    call chsrw
    jnc .done
.fail:
    xor ah, ah
    mov dl, [drive]
    int 0x13                    ; reiniciar el controlador
    dec byte [tries]
    jnz .try
    stc
    ret
.done:
    clc
    ret

; chsrw: lo mismo con el método viejo (un sector por vez)
chsrw:
    mov si, [dapp]
    movzx ecx, word [si+2]
    mov eax, [si+8]
    mov [curl], eax
    mov bx, [si+4]
    mov es, [si+6]
.s:
    push ecx
    mov eax, [curl]
    xor edx, edx
    movzx ecx, byte [spt]
    div ecx
    inc dl
    mov [secn], dl
    xor edx, edx
    movzx ecx, byte [nheads]
    div ecx
    mov dh, dl
    mov ch, al
    mov cl, ah
    shl cl, 6
    or cl, [secn]
    mov dl, [drive]
    mov ah, [opv]
    sub ah, 0x40
    mov al, 1
    int 0x13
    pop ecx
    jc .e
    add bx, 512
    inc dword [curl]
    dec ecx
    jnz .s
    xor ax, ax
    mov es, ax
    clc
    ret
.e: mov [errc], ah
    xor ax, ax
    mov es, ax
    stc
    ret
drive: db 0
extok: db 0
spt: db 63
nheads: db 255
tries: db 0
errc: db 0
opv: db 0
secn: db 0
dapp: dw 0
curl: dd 0
msg: db "error de disco AH=", 0
msg2: db " DL=", 0
msg3: db " EXT=", 0
dap0:
    db 16, 0
    dw STAGE2_SECT
    dw 0x8000, 0x0000
    dq 1
times 446-($-$$) db 0
; tabla de particiones mínima (partición activa) para BIOS que la exigen al arrancar como disco duro
db 0x80, 0, 2, 0, 0xDA, 0xFF, 0xFF, 0xFF
dd 1, 8191
times 510-($-$$) db 0
dw 0xAA55
