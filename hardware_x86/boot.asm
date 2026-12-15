; Sector de arranque (BIOS, modo real) + puente para usar la BIOS (INT 13h) desde modo protegido.
; Toda la E/S de disco usa el MISMO dispositivo del que se arrancó (DL de la BIOS): nunca toca otros discos.
BITS 16
ORG 0x7C00
DAP    equ 0x7100          ; paquete de direcciones de disco (16 bytes)
OPB    equ 0x7110          ; 0x42 leer / 0x43 escribir
STAT   equ 0x7111          ; 0 = bien
ESPSAV equ 0x7114
ENTRY  equ 0x7120          ; dirección de bios_io para el código en C
start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7000
    mov [drive], dl
    mov ax, 0x2401              ; A20 por la BIOS (si existe)
    int 0x15
    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al
    mov si, dap0
    mov dl, [drive]
    mov ah, 0x42
    int 0x13
    jc fallo
    cli                         ; la BIOS puede devolver con interrupciones activas
    lgdt [gdtr]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp 0x08:pm
fallo:
    mov si, msg
.l: lodsb
    test al, al
    jz .h
    mov ah, 0x0E
    int 0x10
    jmp .l
.h: hlt
    jmp .h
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
    call 0x8000
.h: hlt
    jmp .h

; bios_io: ejecuta INT 13h con el paquete en DAP/OPB y deja el resultado en STAT. Conserva registros.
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
    mov dl, [drive]
    mov si, DAP
    mov ah, [OPB]
    xor al, al
    int 0x13
    mov byte [STAT], 0
    jnc .ok
    mov byte [STAT], 1
.ok:
    cli
    in al, 0x92                 ; reasegurar A20 tras la BIOS
    or al, 2
    and al, 0xFE
    out 0x92, al
    lgdt [gdtr]
    mov eax, cr0
    or eax, 1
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
    dq 0x00CF9A000000FFFF       ; 0x08 código 32 bits plano
    dq 0x00CF92000000FFFF       ; 0x10 datos 32 bits plano
    dq 0x00009A000000FFFF       ; 0x18 código 16 bits
    dq 0x000092000000FFFF       ; 0x20 datos 16 bits
gdtr:
    dw gdtr - gdt - 1
    dd gdt
ridt:
    dw 0x3FF
    dd 0
drive: db 0
msg: db "error leyendo el disco", 0
align 4
dap0:
    db 16, 0
    dw STAGE2_SECT
    dw 0x8000, 0x0000
    dq 1
times 510-($-$$) db 0
dw 0xAA55
