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
 *       0xFF10 CON_OUT    (escribir un carácter Unicode ; 12 = vuelve arriba a la izquierda ; 16 a 31 = color: 16 + 0 negro, 1 rojo, 2 verde, 3 amarillo, 4 azul, 5 violeta, 6 celeste, 7 normal, y 8 a 15 los mismos más claros [tk75])
 *       0xFF20 POWER      (escribir = apagar)
 *       0xFF32 ESPERA     (escribir = esperar esas milésimas de segundo, o hasta que toquen una tecla ; con --teclas no espera [tk75])
 *       0xFF30 CLOCK      (leer = instrucciones ejecutadas ; escribir = la cuenta vuelve a cero, y con ella el límite de pasos [tk63])
 *       0xFF40 KEY        (leer = siguiente tecla pulsada, o 0 si no hay; no bloquea. Enter = 10)
 *       0xFF41 KEY_WAIT   (leer = espera hasta que haya una tecla; cuenta como 1 instrucción; 0 solo si se cierra la entrada)
 *
 * Compilar:  gcc -O2 -o maquina maquina.c
 * Uso:       ./maquina disco.img [--max-pasos N] [--teclas "texto": lee eso en vez del teclado] [--empezar "texto": lee eso primero, y después el teclado]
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
static uint32_t r[17];               /* la 17 recibe lo que se escribe en r0 */
typedef struct { const void *h; uint32_t imm; uint8_t rd, rs; } Sep;   /* una instrucción ya separada */
static Sep sep[MEMSZ + 1];
static uint8_t lista[MEMSZ];         /* 1 = la palabra de esa dirección ya está separada en sep[] */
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
    if (isatty(1) && write(1, "\x1b[0m\n", 5) < 0) { }     /* tk75: que no quede el color de la ultima letra */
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
static int sigue = 0;                /* --empezar "texto": cuando se termina, sigue el teclado */

static uint32_t leer_tecla(int esperar) {   /* esperar=0: 0 si no hay; esperar=1: bloquea (0 solo si se cierra la entrada) */
    if (teclas && sigue && !teclas[teclas_i]) teclas = NULL;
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

static const char *ruta_disco;
static void escribir(size_t base) {  /* cada sector va al archivo en el momento, como en el pendrive: lo que se guardo queda, aunque despues se corte con Ctrl-C */
    FILE *f = fopen(ruta_disco, "r+b");
    if (!f || fseek(f, (long)base * 4, SEEK_SET) || fwrite(disco + base, 4, SECTOR, f) != SECTOR || fclose(f)) { fprintf(stderr, "no se pudo escribir %s\n", ruta_disco); exit(1); }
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
        escribir(base);
    }
}

static void esperar_ms(uint32_t ms) {   /* tk75: para que se pueda mirar ; una tecla la corta (y queda para leer) */
    if ((teclas && !sigue) || !isatty(1)) return;
    if (!term_listo) term_sin_eco();
    fflush(stdout);
    struct pollfd p = { 0, POLLIN, 0 };
    poll(&p, 1, ms < 10000 ? (int)ms : 10000);
}

static void putchar_utf8(uint32_t v) {
    if (v >= 0x110000) v = '?';
    if (v == 12) { fputs("\x1b[H", stdout); return; }
    if (v >= 16 && v < 32) { if (v == 23) fputs("\x1b[0m", stdout); else printf("\x1b[%um", v < 24 ? v + 14 : v + 66); return; }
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
        case 0xFF32: esperar_ms(v); break;
        default: break;
    }
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "uso: %s disco.img [--max-pasos N]\n", argv[0]); return 1; }
    uint64_t max_pasos = 2000000000ULL;
    for (int i = 2; i + 1 < argc; i++)
        if (!strcmp(argv[i], "--max-pasos")) max_pasos = strtoull(argv[i + 1], NULL, 10);
        else if (!strcmp(argv[i], "--teclas")) teclas = argv[i + 1];
        else if (!strcmp(argv[i], "--empezar")) { teclas = argv[i + 1]; sigue = 1; }
    ruta_disco = argv[1]; cargar(argv[1]);

    for (int i = 0; i < SECTOR; i++) mem[i] = (size_t)i < disco_n ? disco[i] : 0;
    uint64_t quedan = max_pasos, antes = 0;       /* pasos que quedan hasta el límite, y los de antes de la última vez que se escribió CLOCK */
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
#define N (max_pasos - quedan)                       /* pasos desde la ultima vez que se escribio CLOCK */
#define PC ((uint32_t)(ip - sep) & 0xFFFF)
    SIGUE;
L_VUELTA: ip = sep + 1; d = sep; goto *d->h;
L_SEPARAR: {
        uint32_t a = (uint32_t)(d - sep), w = mem[a], op = w >> 24, rd = (w >> 20) & 15, imm = w & 0xFFFF, simm = (imm & 0x8000) ? (imm | 0xFFFF0000u) : imm;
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
L_LD: { uint32_t a = (RS + d->imm) & 0xFFFF;
        if (__builtin_expect(a >= 0xFF00, 0)) RD = (a == 0xFF30) ? (uint32_t)N : (a == 0xFF40) ? leer_tecla(0) : (a == 0xFF41) ? leer_tecla(1) : 0; else RD = mem[a];
        SIGUE; }
L_ST: { uint32_t a = (RS + d->imm) & 0xFFFF, v = RD;
        if (__builtin_expect(a >= 0xFF00, 0)) {
            dev_escribir(a, v);
            if (a == 0xFF00 && v == 1) for (int i = 0; i < SECTOR; i++) { uint32_t q = (ddir + i) & 0xFFFF; if (lista[q]) { lista[q] = 0; sep[q].h = &&L_SEPARAR; } }
            if (a == 0xFF30) { antes += N; quedan = max_pasos; }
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
L_ILEGAL:
    printf("\n[MÁQUINA] instrucción ilegal 0x%08x en 0x%04x\n", d->imm, (uint32_t)(d - sep));
    encendida = 0;
fin:
    pasos = antes + N;
    fflush(stdout);
    if (encendida) printf("\n[MÁQUINA] límite de %llu pasos alcanzado; disco guardado.\n", (unsigned long long)max_pasos);
    return 0;
}
