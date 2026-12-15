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
static u32 r[16];

static inline void outb(u16 p, u8 v){ __asm__ volatile("outb %0,%1"::"a"(v),"Nd"(p)); }
static inline u8 inb(u16 p){ u8 v; __asm__ volatile("inb %1,%0":"=a"(v):"Nd"(p)); return v; }
static inline void outw(u16 p, u16 v){ __asm__ volatile("outw %0,%1"::"a"(v),"Nd"(p)); }
static inline u16 inw(u16 p){ u16 v; __asm__ volatile("inw %1,%0":"=a"(v):"Nd"(p)); return v; }

/* ---------- consola: serie + VGA ---------- */
static int vx, vy;
static volatile u16 *const vga = (volatile u16 *)0xB8000;
static void vga_clear(void){ for(int i=0;i<80*25;i++) vga[i]=0x0720; vx=vy=0; }
static void vga_scroll(void){ for(int i=0;i<80*24;i++) vga[i]=vga[i+80]; for(int i=80*24;i<80*25;i++) vga[i]=0x0720; vy=24; }
static u8 cp437(u32 v){
    switch(v){
        case 0xE1: return 0xA0; case 0xE9: return 0x82; case 0xED: return 0xA1; case 0xF3: return 0xA2; case 0xFA: return 0xA3;
        case 0xF1: return 0xA4; case 0xD1: return 0xA5; case 0xBF: return 0xA8; case 0xA1: return 0xAD; case 0xFC: return 0x81;
        case 0xC1: return 'A'; case 0xC9: return 0x90; case 0xCD: return 'I'; case 0xD3: return 'O'; case 0xDA: return 'U';
    }
    if(v<0x80) return (u8)v;
    if(v==0x2192) return 0x1A; if(v==0x2264) return 0xF3; if(v==0x2265) return 0xF2; if(v==0xD7) return 'x';
    return '?';
}
static void vga_put(u32 v){
    if(v=='\n'){ vx=0; if(++vy>=25) vga_scroll(); return; }
    if(v=='\r') return;
    vga[vy*80+vx]=(u16)(0x0700|cp437(v));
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
            vga_clear();
            for(int i=0;i<16;i++) r[i]=0;
            for(int i=0;i<SECTOR;i++) mem[i]=0;
            for(int i=SECTOR;i<MEMSZ;i++) mem[i]=0;
            dsec=0; ddir=0; disco_cmd(1);       /* arranque: el sector 0 va a la dirección 0 */
            u32 pc=0, n=0; int enc=1;
            while(enc && n<MAXP){
                u32 w=mem[pc]; pc=(pc+1)&0xFFFF; n++;
                u32 op=w>>24, rd=(w>>20)&15, rs=(w>>16)&15, imm=w&0xFFFF;
                u32 simm=(imm&0x8000)?(imm|0xFFFF0000u):imm;
                switch(op){
                    case 27:{ u32 a=(r[rs]+simm)&0xFFFF; if(a>=0xFF00) r[rd]=(a==0xFF30)?n:0; else r[rd]=mem[a]; break; }
                    case 28:{ u32 a=(r[rs]+simm)&0xFFFF;
                        if(a>=0xFF00){ u32 v=r[rd];
                            switch(a){ case 0xFF00: disco_cmd(v); break; case 0xFF01: dsec=v; break; case 0xFF02: ddir=v&0xFFFF; break;
                                case 0xFF10: con(v); break; case 0xFF20: enc=0; break; default: break; }
                        } else mem[a]=r[rd];
                        break; }
                                case 1:  r[rd]=imm; break;
                                case 2:  r[rd]=imm<<16; break;
                                case 3:  r[rd]=r[rs]; break;
                                case 4:  r[rd]+=r[rs]; break;
                                case 5:  r[rd]-=r[rs]; break;
                                case 6:  r[rd]*=r[rs]; break;
                                case 7:  r[rd]&=r[rs]; break;
                                case 8:  r[rd]|=r[rs]; break;
                                case 9:  r[rd]^=r[rs]; break;
                                case 10: r[rd]<<=(r[rs]&31); break;
                                case 11: r[rd]>>=(r[rs]&31); break;
                                case 12: r[rd]=r[rs]?r[rd]%r[rs]:0; break;
                                case 13: r[rd]=r[rd]<r[rs]; break;
                                case 14: r[rd]=r[rd]==r[rs]; break;
                                case 15: r[rd]=r[rs]?r[rd]/r[rs]:0; break;
                                case 16: r[rd]+=simm; break;
                                case 17: r[rd]*=imm; break;
                                case 18: r[rd]&=imm; break;
                                case 19: r[rd]|=imm; break;
                                case 20: r[rd]^=imm; break;
                                case 21: r[rd]<<=(imm&31); break;
                                case 22: r[rd]>>=(imm&31); break;
                                case 23: r[rd]=imm?r[rd]%imm:0; break;
                                case 24: r[rd]=r[rd]<imm; break;
                                case 25: r[rd]=r[rd]==imm; break;
                                case 26: r[rd]=imm?r[rd]/imm:0; break;
                                case 29: pc=(pc+simm)&0xFFFF; break;
                                case 30: if(r[rd]==0) pc=(pc+simm)&0xFFFF; break;
                                case 31: if(r[rd]!=0) pc=(pc+simm)&0xFFFF; break;
                                case 32: r[14]=pc; pc=imm; break;
                                case 33: r[14]=pc; pc=r[rs]&0xFFFF; break;
                                case 34: pc=r[14]&0xFFFF; break;
                                case 35: pc=r[rs]&0xFFFF; break;
                                case 0:  enc=0; break;
                                default:
                                    txt("\n[MÁQUINA] instrucción ilegal 0x"); for(int k=28;k>=0;k-=4){ u32 d=(w>>k)&15; con(d<10?'0'+d:'a'+d-10);} txt("\n");
                                    enc=0;
                }
                r[0]=0;
            }
            if(enc){ txt("\n[MÁQUINA] límite de "); numero(MAXP); txt(" pasos alcanzado; disco guardado.\n"); }
            txt("\n[FIN] puede apagar el equipo.\n");
            apagar();
        }
