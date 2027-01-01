/*
 * MÁQUINA en hardware real x86 (BIOS, sin sistema operativo). Mismo contrato que maquina.c:
 * palabras de 32 bits, 65536 palabras de memoria, 16 registros (r0 = 0), sector de 256 palabras.
 * Dispositivos: disco por BIOS INT 13h (el mismo del que se arrancó: USB, SATA, IDE...), consola por puerto serie COM1 (UTF-8) y pantalla VGA de texto,
 * apagado por ACPI. El disco de la máquina empieza en el sector LBA VMBASE del disco físico.
 */
typedef unsigned int u32; typedef unsigned short u16; typedef unsigned char u8;
#ifndef MAXP
#define MAXP 2000000000u
#endif
#define VMBASE 64u               /* LBA (de 512 bytes) donde empieza el disco de la máquina */
#define SECTOR 256
#define MEMSZ 65536

static u32 mem[MEMSZ];
static u32 r[17];                /* la 17 recibe lo que se escribe en r0 */
typedef struct { const void *h; u32 imm; u8 rd, rs; } Sep;      /* una instruccion ya separada */
static Sep sep[MEMSZ + 1]; static u8 lista[MEMSZ];

static inline void outb(u16 p, u8 v){ __asm__ volatile("outb %0,%1"::"a"(v),"Nd"(p)); }
static inline u8 inb(u16 p){ u8 v; __asm__ volatile("inb %1,%0":"=a"(v):"Nd"(p)); return v; }
static inline void outw(u16 p, u16 v){ __asm__ volatile("outw %0,%1"::"a"(v),"Nd"(p)); }
static inline u16 inw(u16 p){ u16 v; __asm__ volatile("inw %1,%0":"=a"(v):"Nd"(p)); return v; }

/* ---------- consola: serie + VGA ---------- */
static int vx, vy;
static volatile u16 *const vga = (volatile u16 *)0xB8000;
static void cursor(int ver){      /* tk76: la rayita que parpadea: donde va la proxima letra, mientras espera que escriban ; si no, escondida (la BIOS la dejaba quieta arriba de una letra) */
    static int era=-2; int p=ver?vy*80+vx:-1; if(p==era) return; era=p;
    outb(0x3D4,0x0A); outb(0x3D5,ver?0x0E:0x20); if(!ver) return;
    outb(0x3D4,0x0B); outb(0x3D5,0x0F); outb(0x3D4,0x0E); outb(0x3D5,(u8)(p>>8)); outb(0x3D4,0x0F); outb(0x3D5,(u8)p);
}
static void vga_clear(void){ for(int i=0;i<80*25;i++) vga[i]=0x0720; vx=vy=0; }
static void vga_scroll(void){ for(int i=0;i<80*24;i++) vga[i]=vga[i+80]; for(int i=80*24;i<80*25;i++) vga[i]=0x0720; vy=24; }
static u8 cp437(u32 v){
    switch(v){
    case 0xE1: return 0xA0; case 0xE9: return 0x82; case 0xED: return 0xA1; case 0xF3: return 0xA2; case 0xFA: return 0xA3;
    case 0xF1: return 0xA4; case 0xD1: return 0xA5; case 0xBF: return 0xA8; case 0xA1: return 0xAD; case 0xFC: return 0x81;
    case 0xC1: return 'A'; case 0xC9: return 0x90; case 0xCD: return 'I'; case 0xD3: return 'O'; case 0xDA: return 'U';
    }
    if(v<0x80) return (u8)v;
    if(v==0x2588) return 0xDB; if(v==0x2591) return 0xB0; if(v==0xB7) return 0xFA;      /* tk75: la pantalla de "vida" */
    if(v==0x25B2) return 0x1E; if(v==0x25BA) return 0x10; if(v==0x25BC) return 0x1F; if(v==0x25C4) return 0x11;
    if(v==0x2192) return 0x1A; if(v==0x2264) return 0xF3; if(v==0x2265) return 0xF2; if(v==0xD7) return 'x';
    return '?';
}
static u16 color=0x0700;
static void vga_put(u32 v){
    if(v==12){ vx=vy=0; cursor(0); return; }           /* tk75: arriba a la izquierda */
    if(v>=16&&v<32){ static const u8 c[8]={0,4,2,6,1,5,3,7}; color=(u16)((c[v&7]|(v&8))<<8); return; }   /* color */
    if(v=='\n'){ vx=0; if(++vy>=25) vga_scroll(); return; }
    if(v=='\r') return;
    if(v==8){ if(vx>0) vx--; return; }      /* Backspace: retrocede (el kernel borra con "\b \b") */
    vga[vy*80+vx]=(u16)(color|cp437(v));
    if(++vx>=80){ vx=0; if(++vy>=25) vga_scroll(); }
}
static int ser_ok=1;
static void ser(u8 c){            /* sin puerto serie real no hay que colgarse */
    if(!ser_ok) return;
    if(inb(0x3FD)==0xFF){ ser_ok=0; return; }
    for(u32 k=0;k<200000u;k++) if(inb(0x3FD)&0x20){ outb(0x3F8,c); return; }
    ser_ok=0;
}
static void con(u32 v){
    if(v>=0x110000) v='?';
    if(v<0x80) ser((u8)v);
    else if(v<0x800){ ser(0xC0|(v>>6)); ser(0x80|(v&0x3F)); }
    else if(v<0x10000){ ser(0xE0|(v>>12)); ser(0x80|((v>>6)&0x3F)); ser(0x80|(v&0x3F)); }
    else { ser(0xF0|(v>>18)); ser(0x80|((v>>12)&0x3F)); ser(0x80|((v>>6)&0x3F)); ser(0x80|(v&0x3F)); }
    vga_put(v);
}
static void txt(const char *s){      /* decodifica UTF-8 del fuente */
    while(*s){ u32 c=(u8)*s++;
        if(c>=0xF0){ c=((c&7)<<18)|(((u8)*s++&0x3F)<<12); c|=((u8)*s++&0x3F)<<6; c|=((u8)*s++&0x3F); }
        else if(c>=0xE0){ c=((c&15)<<12)|(((u8)*s++&0x3F)<<6); c|=((u8)*s++&0x3F); }
        else if(c>=0xC0){ c=((c&31)<<6)|((u8)*s++&0x3F); }
        con(c); } }
static void numero(u32 n){ char b[12]; int i=0; if(!n) b[i++]='0'; while(n){ b[i++]=(char)('0'+n%10); n/=10; } while(i) con((u8)b[--i]); }

/* ---------- disco: BIOS INT 13h sobre el dispositivo de arranque ---------- */
#define DAPP ((volatile u8*)0x7100)
#define BOUNCE 0x20000u             /* memoria baja alcanzable por la BIOS */
static int bios_rw(int escribir, u32 lba, u32 nsec){
    volatile u8 *d=DAPP; for(int i=0;i<16;i++) d[i]=0;
    d[0]=16; d[2]=(u8)nsec; d[6]=(u8)(BOUNCE>>4); d[7]=(u8)(BOUNCE>>12);   /* segmento = BOUNCE>>4, offset 0 */
    d[8]=(u8)lba; d[9]=(u8)(lba>>8); d[10]=(u8)(lba>>16); d[11]=(u8)(lba>>24);
    *(volatile u8*)0x7110 = escribir?0x43:0x42; *(volatile u8*)0x7111 = 1;
    (*(void(**)(void))0x7120)();
    return *(volatile u8*)0x7111;
}
static u32 tecla_bios(int esperar){ /* 0 = ninguna; Enter = 10; esperar=1 bloquea en la BIOS */
    if(esperar) cursor(1);
    *(volatile u8*)0x7110 = esperar?0xFD:0xFE; *(volatile u8*)0x7112 = 0;
    (*(void(**)(void))0x7120)();
    u32 k=*(volatile u8*)0x7112; return k==13?10:k;
}
static void esperar_ms(u32 ms){ /* tk75: el reloj de la placa (canal 0 del 8254: baja de a 2, 1193 veces por milesima) */
    if(ms>10000) ms=10000;
    outb(0x43,0); u32 a=inb(0x40); a|=(u32)inb(0x40)<<8; u32 van=0, hay=ms*2386u, vueltas=0;
    while(van<hay && vueltas<400000000u){ outb(0x43,0); u32 b=inb(0x40); b|=(u32)inb(0x40)<<8; van+=(a-b)&0xFFFF; a=b; vueltas++; }
}
static u32 dsec, ddir;
static void disco_cmd(u32 cmd){
    u32 lba=VMBASE+dsec*2; volatile u32 *b=(volatile u32*)BOUNCE;
    if(cmd==1){
        if(bios_rw(0,lba,2)) for(int i=0;i<SECTOR;i++) b[i]=0;
        for(int i=0;i<SECTOR;i++) mem[(ddir+i)&0xFFFF]=b[i];
    } else if(cmd==2){
        for(int i=0;i<SECTOR;i++) b[i]=mem[(ddir+i)&0xFFFF];
        if(bios_rw(1,lba,2)) txt("\n[MÁQUINA] error escribiendo el disco\n");
    }
}
static void apagar(void){
    outw(0x604,0x2000); outw(0xB004,0x2000);      /* QEMU / ACPI */
    for(;;) __asm__ volatile("cli; hlt");
}

__attribute__((section(".text.kmain"))) void kmain(void){
    vga_clear(); cursor(0);
    for(int i=0;i<17;i++) r[i]=0;
    for(int i=0;i<MEMSZ;i++) lista[i]=0;
    for(int i=0;i<SECTOR;i++) mem[i]=0;
    for(int i=SECTOR;i<MEMSZ;i++) mem[i]=0;
    dsec=0; ddir=0; disco_cmd(1);       /* arranque: el sector 0 va a la dirección 0 */
    int encendida = 1; u32 quedan = MAXP;
    /* tk65: cada palabra de programa se separa una sola vez (que instruccion es, registros, numero) y queda lista para la proxima ; si se escribe
     * en esa direccion, se separa de nuevo.  La maquina hace lo mismo que antes, en menos de la mitad del tiempo. */
    static const void *const T[36] = { &&L_HALT, &&L_LI, &&L_LI, &&L_MOV, &&L_ADD, &&L_SUB, &&L_MUL, &&L_AND, &&L_OR, &&L_XOR, &&L_SHL, &&L_SHR, &&L_MOD, &&L_SLT, &&L_SEQ, &&L_DIV,
        &&L_ADDI, &&L_MULI, &&L_ANDI, &&L_ORI, &&L_XORI, &&L_SHLI, &&L_SHRI, &&L_MODI, &&L_SLTI, &&L_SEQI, &&L_DIVI, &&L_LD, &&L_ST, &&L_JMP, &&L_JZ, &&L_JNZ, &&L_CALL, &&L_CALLR, &&L_RET, &&L_JR };
    for (int i = 0; i < 65536; i++) sep[i].h = &&L_SEPARAR;
    sep[65536].h = &&L_VUELTA;                       /* despues de la ultima direccion viene la 0 */
    Sep *ip = sep, *d;                               /* ip = la que sigue (el pc) ; d = la que se ejecuta */
#define SIGUE do { if (__builtin_expect(quedan == 0, 0)) goto fin; quedan--; d = ip++; goto *d->h; } while (0)
#define RD r[d->rd]
#define RS r[d->rs]
#define N (MAXP - quedan)                       /* pasos desde la ultima vez que se escribio CLOCK */
#define PC ((u32)(ip - sep) & 0xFFFF)
    SIGUE;
L_VUELTA: ip = sep + 1; d = sep; goto *d->h;
L_SEPARAR: {
        u32 a = (u32)(d - sep), w = mem[a], op = w >> 24, rd = (w >> 20) & 15, imm = w & 0xFFFF, simm = (imm & 0x8000) ? (imm | 0xFFFF0000u) : imm;
        lista[a] = 1; d->rs = (w >> 16) & 15; d->rd = rd;
        if (op >= 36) { d->h = &&L_ILEGAL; d->imm = w; goto *d->h; }
        d->h = T[op];
        if (rd == 0 && op != 28 && op != 30 && op != 31) d->rd = 16;       /* r0 es siempre 0: lo que se escribe ahi se pierde (ST, JZ y JNZ lo leen) */
        d->imm = op == 2 ? imm << 16 : op == 16 || op == 27 || op == 28 ? simm : op >= 29 && op <= 31 ? (a + 1 + simm) & 0xFFFF : op == 21 || op == 22 ? imm & 31 : imm;
        goto *d->h; }
L_LI:   RD = d->imm; SIGUE;                          /* LI y LUI */
L_MOV:  RD = RS; SIGUE;
L_ADD:  RD += RS; SIGUE;
L_SUB:  RD -= RS; SIGUE;
L_MUL:  RD *= RS; SIGUE;
L_AND:  RD &= RS; SIGUE;
L_OR:   RD |= RS; SIGUE;
L_XOR:  RD ^= RS; SIGUE;
L_SHL:  RD <<= (RS & 31); SIGUE;
L_SHR:  RD >>= (RS & 31); SIGUE;
L_MOD:  RD = RS ? RD % RS : 0; SIGUE;
L_SLT:  RD = RD < RS; SIGUE;                         /* sin signo */
L_SEQ:  RD = RD == RS; SIGUE;
L_DIV:  RD = RS ? RD / RS : 0; SIGUE;
L_ADDI: RD += d->imm; SIGUE;                         /* con signo */
L_MULI: RD *= d->imm; SIGUE;
L_ANDI: RD &= d->imm; SIGUE;
L_ORI:  RD |= d->imm; SIGUE;
L_XORI: RD ^= d->imm; SIGUE;
L_SHLI: RD <<= d->imm; SIGUE;
L_SHRI: RD >>= d->imm; SIGUE;
L_MODI: RD = d->imm ? RD % d->imm : 0; SIGUE;
L_SLTI: RD = RD < d->imm; SIGUE;
L_SEQI: RD = RD == d->imm; SIGUE;
L_DIVI: RD = d->imm ? RD / d->imm : 0; SIGUE;
L_LD: { u32 a = (RS + d->imm) & 0xFFFF;
        if (__builtin_expect(a >= 0xFF00, 0)) RD = (a == 0xFF30) ? N : (a == 0xFF40) ? tecla_bios(0) : (a == 0xFF41) ? tecla_bios(1) : 0; else RD = mem[a];
        SIGUE; }
L_ST: { u32 a = (RS + d->imm) & 0xFFFF, v = RD;
        if (__builtin_expect(a >= 0xFF00, 0)) {
            switch (a) { case 0xFF00: disco_cmd(v); break; case 0xFF01: dsec = v; break; case 0xFF02: ddir = v & 0xFFFF; break;
                         case 0xFF10: con(v); break; case 0xFF32: esperar_ms(v); break; case 0xFF20: encendida = 0; break; default: break; }
            if (a == 0xFF00 && v == 1) for (int i = 0; i < SECTOR; i++) { u32 q = (ddir + i) & 0xFFFF; if (lista[q]) { lista[q] = 0; sep[q].h = &&L_SEPARAR; } }
            if (a == 0xFF30) quedan = MAXP;
            if (!encendida) goto fin;
        } else { mem[a] = v; if (__builtin_expect(lista[a], 0)) { lista[a] = 0; sep[a].h = &&L_SEPARAR; } }
        SIGUE; }
L_JMP:  ip = sep + d->imm; SIGUE;
L_JZ:   if (RD == 0) ip = sep + d->imm; SIGUE;
L_JNZ:  if (RD != 0) ip = sep + d->imm; SIGUE;
L_CALL: r[14] = PC; ip = sep + d->imm; SIGUE;
L_CALLR: r[14] = PC; ip = sep + (RS & 0xFFFF); SIGUE;
L_RET:  ip = sep + (r[14] & 0xFFFF); SIGUE;
L_JR:   ip = sep + (RS & 0xFFFF); SIGUE;
L_HALT: encendida = 0; goto fin;
L_ILEGAL: { u32 w = d->imm;
        txt("\n[MÁQUINA] instrucción ilegal 0x"); for (int k = 28; k >= 0; k -= 4) { u32 q = (w >> k) & 15; con(q < 10 ? '0' + q : 'a' + q - 10); } txt("\n");
        encendida = 0; }
fin:
    if(encendida){ txt("\n[MÁQUINA] límite de "); numero(MAXP); txt(" pasos alcanzado; disco guardado.\n"); }
    txt("\n[FIN] puede apagar el equipo.\n");
    apagar();
}
