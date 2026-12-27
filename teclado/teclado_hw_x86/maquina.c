/*
 * MÁQUINA (versión en C)  -  mismo contrato de hardware que maquina.py.
 * Procesador + disco + consola. No valida, no protege, no decide: toda la
 * lógica y la seguridad están en el código del disco.
 *
 *   - Palabras de 32 bits, memoria de 65536 palabras, 16 registros (r0 = 0).
 *   - Arranque: el sector 0 (256 palabras) se copia a la dirección 0 y se empieza ahí.
 *   - Dispositivos (direcciones >= 0xFF00):
 *       0xFF00 DISK_CMD   (1 = leer sector, 2 = escribir sector)
 *       0xFF01 DISK_SEC   0xFF02 DISK_ADDR (DMA)
 *       0xFF10 CON_OUT    (escribir un carácter Unicode)
 *       0xFF20 POWER      (escribir = apagar)
 *       0xFF30 CLOCK      (leer = instrucciones ejecutadas ; escribir = la cuenta vuelve a cero, y con ella el límite de pasos [tk63])
 *       0xFF40 KEY        (leer = siguiente tecla pulsada, o 0 si no hay; no bloquea. Enter = 10)
 *       0xFF41 KEY_WAIT   (leer = espera hasta que haya una tecla; cuenta como 1 instrucción; 0 solo si se cierra la entrada)
 *
 * Compilar:  gcc -O2 -o maquina maquina.c
 * Uso:       ./maquina disco.img [--max-pasos N]
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <poll.h>
#include <termios.h>
#include <signal.h>

#define SECTOR 256
#define MEMSZ 65536

static uint32_t mem[MEMSZ];
static uint32_t r[16];
static uint32_t *disco = NULL;
static size_t disco_n = 0;           /* palabras */
static uint32_t dsec = 0, ddir = 0;
static int encendida = 1;
static uint64_t pasos = 0;
static struct termios term_orig;
static int term_cambiada = 0;
static void term_restaurar(void) { if (term_cambiada) tcsetattr(0, TCSANOW, &term_orig); }
static void term_senal(int sig) {      /* Ctrl-C / kill: atexit no corre, así que se restaura acá (tcsetattr es seguro en un manejador) */
    if (term_cambiada) tcsetattr(0, TCSANOW, &term_orig);
    _exit(128 + sig);
}
static int term_listo = 0;
static void term_sin_eco(void) {     /* solo cuando el programa pide teclado: el programa ya hace su propio eco */
    term_listo = 1;
    if (!isatty(0) || tcgetattr(0, &term_orig) != 0) return;
    struct termios t = term_orig; t.c_lflag &= ~(tcflag_t)(ECHO | ICANON); t.c_cc[VMIN] = 1; t.c_cc[VTIME] = 0;
    if (tcsetattr(0, TCSANOW, &t) == 0) {
        term_cambiada = 1; atexit(term_restaurar);
        signal(SIGINT, term_senal); signal(SIGTERM, term_senal); signal(SIGHUP, term_senal);
    }
}
static const char *teclas = NULL;    /* --teclas "texto": entrada simulada (reproducible) */
static size_t teclas_i = 0;

static uint32_t leer_tecla(int esperar) {   /* esperar=0: 0 si no hay; esperar=1: bloquea (0 solo si se cierra la entrada) */
    if (teclas) return teclas[teclas_i] ? (uint32_t)(unsigned char)teclas[teclas_i++] : 0;
    if (!term_listo) term_sin_eco();
    if (esperar) fflush(stdout);        /* que el prompt sin salto de línea se vea antes de esperar */
    struct pollfd p = { 0, POLLIN, 0 };
    if (poll(&p, 1, esperar ? -1 : 0) <= 0) return 0;
    unsigned char c;
    if (read(0, &c, 1) != 1) return 0;
    if (c == 4) return 0;                /* Ctrl-D: fin de la entrada */
    return c == 13 ? 10 : c;
}

static void cargar(const char *ruta) {
    FILE *f = fopen(ruta, "rb");
    if (!f) { fprintf(stderr, "no se pudo abrir %s\n", ruta); exit(1); }
    fseek(f, 0, SEEK_END);
    long bytes = ftell(f);
    fseek(f, 0, SEEK_SET);
    disco_n = (size_t)bytes / 4;
    disco = (uint32_t *)calloc(disco_n ? disco_n : 1, sizeof(uint32_t));
    if (disco_n && fread(disco, 4, disco_n, f) != disco_n) { fprintf(stderr, "lectura incompleta\n"); exit(1); }
    fclose(f);
}

static void guardar(const char *ruta) {
    FILE *f = fopen(ruta, "wb");
    if (!f) { fprintf(stderr, "no se pudo escribir %s\n", ruta); exit(1); }
    fwrite(disco, 4, disco_n, f);
    fclose(f);
}

static void disco_cmd(uint32_t cmd) {
    size_t base = (size_t)dsec * SECTOR;
    if (cmd == 1) {
        for (int i = 0; i < SECTOR; i++) {
            size_t j = base + i;
            mem[(ddir + i) & 0xFFFF] = j < disco_n ? disco[j] : 0;
        }
    } else if (cmd == 2) {
        if (disco_n < base + SECTOR) {
            disco = (uint32_t *)realloc(disco, (base + SECTOR) * sizeof(uint32_t));
            memset(disco + disco_n, 0, (base + SECTOR - disco_n) * sizeof(uint32_t));
            disco_n = base + SECTOR;
        }
        for (int i = 0; i < SECTOR; i++) disco[base + i] = mem[(ddir + i) & 0xFFFF];
    }
}

static void putchar_utf8(uint32_t v) {
    if (v >= 0x110000) v = '?';
    if (v < 0x80) putchar((int)v);
    else if (v < 0x800) { putchar(0xC0 | (v >> 6)); putchar(0x80 | (v & 0x3F)); }
    else if (v < 0x10000) { putchar(0xE0 | (v >> 12)); putchar(0x80 | ((v >> 6) & 0x3F)); putchar(0x80 | (v & 0x3F)); }
    else { putchar(0xF0 | (v >> 18)); putchar(0x80 | ((v >> 12) & 0x3F)); putchar(0x80 | ((v >> 6) & 0x3F)); putchar(0x80 | (v & 0x3F)); }
}

static void dev_escribir(uint32_t a, uint32_t v) {
    switch (a) {
        case 0xFF00: disco_cmd(v); break;
        case 0xFF01: dsec = v; break;
        case 0xFF02: ddir = v & 0xFFFF; break;
        case 0xFF10: putchar_utf8(v); break;
        case 0xFF20: encendida = 0; break;
        default: break;
    }
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "uso: %s disco.img [--max-pasos N]\n", argv[0]); return 1; }
    uint64_t max_pasos = 2000000000ULL;
    for (int i = 2; i + 1 < argc; i++)
        if (!strcmp(argv[i], "--max-pasos")) max_pasos = strtoull(argv[i + 1], NULL, 10);
        else if (!strcmp(argv[i], "--teclas")) teclas = argv[i + 1];
    cargar(argv[1]);

    for (int i = 0; i < SECTOR; i++) mem[i] = (size_t)i < disco_n ? disco[i] : 0;
    uint32_t pc = 0;
    uint64_t n = 0, antes = 0;            /* pasos desde la última vez que se escribió CLOCK, y los de antes */
    while (encendida && n < max_pasos) {
        uint32_t w = mem[pc];
        pc = (pc + 1) & 0xFFFF;
        n++;
        uint32_t op = w >> 24, rd = (w >> 20) & 15, rs = (w >> 16) & 15, imm = w & 0xFFFF;
        uint32_t simm = (imm & 0x8000) ? (imm | 0xFFFF0000u) : imm;   /* extensión de signo */
        switch (op) {
            case 27: {                                   /* LD */
                uint32_t a = (r[rs] + simm) & 0xFFFF;
                if (a >= 0xFF00) {
                    pasos = n;
                    r[rd] = (a == 0xFF30) ? (uint32_t)(pasos & 0xFFFFFFFFu) : (a == 0xFF40) ? leer_tecla(0) : (a == 0xFF41) ? leer_tecla(1) : 0;
                } else r[rd] = mem[a];
                break; }
            case 28: {                                   /* ST */
                uint32_t a = (r[rs] + simm) & 0xFFFF;
                if (a >= 0xFF00) { pasos = n; dev_escribir(a, r[rd]); if (a == 0xFF30) { antes += n; n = 0; } }
                else mem[a] = r[rd];
                break; }
            case 1:  r[rd] = imm; break;                 /* LI */
            case 2:  r[rd] = imm << 16; break;           /* LUI */
            case 3:  r[rd] = r[rs]; break;               /* MOV */
            case 4:  r[rd] += r[rs]; break;              /* ADD */
            case 5:  r[rd] -= r[rs]; break;              /* SUB */
            case 6:  r[rd] *= r[rs]; break;              /* MUL */
            case 7:  r[rd] &= r[rs]; break;              /* AND */
            case 8:  r[rd] |= r[rs]; break;              /* OR */
            case 9:  r[rd] ^= r[rs]; break;              /* XOR */
            case 10: r[rd] <<= (r[rs] & 31); break;      /* SHL */
            case 11: r[rd] >>= (r[rs] & 31); break;      /* SHR */
            case 12: r[rd] = r[rs] ? r[rd] % r[rs] : 0; break;   /* MOD */
            case 13: r[rd] = r[rd] < r[rs]; break;       /* SLT (sin signo) */
            case 14: r[rd] = r[rd] == r[rs]; break;      /* SEQ */
            case 15: r[rd] = r[rs] ? r[rd] / r[rs] : 0; break;   /* DIV */
            case 16: r[rd] += simm; break;               /* ADDI (con signo) */
            case 17: r[rd] *= imm; break;                /* MULI */
            case 18: r[rd] &= imm; break;                /* ANDI */
            case 19: r[rd] |= imm; break;                /* ORI */
            case 20: r[rd] ^= imm; break;                /* XORI */
            case 21: r[rd] <<= (imm & 31); break;        /* SHLI */
            case 22: r[rd] >>= (imm & 31); break;        /* SHRI */
            case 23: r[rd] = imm ? r[rd] % imm : 0; break;       /* MODI */
            case 24: r[rd] = r[rd] < imm; break;         /* SLTI */
            case 25: r[rd] = r[rd] == imm; break;        /* SEQI */
            case 26: r[rd] = imm ? r[rd] / imm : 0; break;       /* DIVI */
            case 29: pc = (pc + simm) & 0xFFFF; break;   /* JMP */
            case 30: if (r[rd] == 0) pc = (pc + simm) & 0xFFFF; break;   /* JZ */
            case 31: if (r[rd] != 0) pc = (pc + simm) & 0xFFFF; break;   /* JNZ */
            case 32: r[14] = pc; pc = imm; break;        /* CALL */
            case 33: r[14] = pc; pc = r[rs] & 0xFFFF; break;     /* CALLR */
            case 34: pc = r[14] & 0xFFFF; break;         /* RET */
            case 35: pc = r[rs] & 0xFFFF; break;         /* JR */
            case 0:  encendida = 0; break;               /* HALT */
            default:
                printf("\n[MÁQUINA] instrucción ilegal 0x%08x en 0x%04x\n", w, (pc - 1) & 0xFFFF);
                encendida = 0;
        }
        r[0] = 0;
    }
    pasos = antes + n;
    fflush(stdout);
    guardar(argv[1]);
    if (encendida) printf("\n[MÁQUINA] límite de %llu pasos alcanzado; disco guardado.\n", (unsigned long long)max_pasos);
    return 0;
}
