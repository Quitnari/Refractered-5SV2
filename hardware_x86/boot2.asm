; Segunda etapa (cargada en 0x8000, entra en modo real): pasa a modo protegido y ofrece el puente a la BIOS.
BITS 16
ORG 0x8000
DAP    equ 0x7100
OPB    equ 0x7110
STAT   equ 0x7111
ESPSAV equ 0x7114
ENTRY  equ 0x7120
DPTR   equ 0x7124
KEYV   equ 0x7112
start2:
    cli
    lgdt [gdtr]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp 0x08:pm
BITS 32
pm:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x90000
    mov dword [ENTRY], bios_io
    call 0x8400
.h: hlt
    jmp .h

; bios_io: ejecuta la lectura/escritura pedida en DAP/OPB con la rutina diskrw del sector de arranque. Conserva registros.
bios_io:
    pushad
    mov [ESPSAV], esp
    cli
    jmp 0x18:pm16_in
BITS 16
pm16_in:
    mov ax, 0x20
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax
    mov eax, cr0
    and eax, 0xFFFFFFFE
    mov cr0, eax
    jmp 0x0000:real_in
real_in:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7000
    lidt [ridt]
    sti
    cmp byte [OPB], 0xFD        ; 0xFD = esperar una tecla (INT 16h AH=0 bloquea hasta que haya)
    jne .no_espera
    mov byte [KEYV], 0
.espera:
    xor ah, ah
    int 0x16
    test al, al
    jz .espera                  ; tecla especial (AL=0): seguir esperando
    mov [KEYV], al
    mov byte [STAT], 0
    jmp .ok
.no_espera:
    cmp byte [OPB], 0xFE        ; 0xFE = mirar si hay tecla (INT 16h AH=1), sin esperar
    jne .disco
    mov byte [KEYV], 0
    mov ah, 1
    int 0x16
    jz .sin_tecla               ; ZF=1: no hay tecla
    xor ah, ah
    int 0x16
    mov [KEYV], al              ; AL = ASCII (0 si es tecla especial)
.sin_tecla:
    mov byte [STAT], 0
    jmp .ok
.disco:
    mov si, DAP
    mov ah, [OPB]
    call word [DPTR]
    mov byte [STAT], 0
    jnc .ok
    mov byte [STAT], 1
.ok:
    cli
    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al
    lgdt [gdtr]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp 0x08:pm32_back
BITS 32
pm32_back:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, [ESPSAV]
    popad
    ret

align 8
gdt:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
    dq 0x00009A000000FFFF
    dq 0x000092000000FFFF
gdtr:
    dw gdtr - gdt - 1
    dd gdt
ridt:
    dw 0x3FF
    dd 0
times 1024-($-$$) db 0
