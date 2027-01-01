/* vida.c: un robot que vive solo (tk75).  C chico: todo son palabras sin signo de 32 bits ; lo traduce compilador.py, y el mismo archivo anda con gcc.
   W: se guarda en el disco ; T: no.  Un mapa es de 16 por fila: el lugar (x, y) es y * 16 + x. */
#ifndef UMB
#define UMB 150            /* si lo que tiene a mano interesa poco, mira que hay detras de lo que sabe sacar del medio */
#define IFR 8              /* cuanto le interesa un lugar que no vio */
#define IFX 20             /* y si esta detras de algo que sabe sacar */
#define ISA 20             /* y otra casa */
#endif
/* ===== lo que sabe y como decide (no sabe que hace cada boton, ni que es cada cosa, ni que hay que hacer) ===== */
W S[8];                    /* lo que siente: 0 x, 1 y, 2 rumbo (0 norte, 1 este, 2 sur, 3 oeste), 3 distancia a lo que tiene adelante, 4 que es eso, 5 bateria, 6 que lleva, 7 en que casa esta */
W A0[8];                   /* lo mismo, antes de apretar */
W NB, NAC;                 /* cuantos botones tiene ; cuantas veces apreto */
W MA[256], MO[256], MT[256];   /* el mapa, 16 por fila: 0 = no lo vio, cosa + 1 ; como estaba la primera vez ; cuando lo vio */
W MJ[256];                 /* de donde a donde lleva lo que lo manda lejos (lugar + 1) */
W CX[448], CR[448], CU[448], NCX;   /* lo que le paso: boton << 11 | rumbo << 9 | adelante << 5 | lleva << 1 | trabado a 2 ; que cambio ; cuando */
W RG[432], RN[54];         /* las leyes que saco: 8 por boton y aspecto: mascara << 21 | valor << 10 | efecto */
W PR[72];                  /* que probo: boton, delante de que, llevando que (un bit) */
W US[9], NU[9], SU[9];     /* por boton: cuantas veces lo uso ; veces seguidas que no hizo nada y tenia que hacer ; sospechas de que cambio */
W T0[9], DES, HAS;             /* cuando empezo a salir distinto ; (solo lo de despues) */
W FAL;                     /* veces que un boton fallo y a la otra anduvo */
W FB[9];
W MUERE, NMU, NBI, NTO, NSA;   /* ya sabe lo que es quedarse sin bateria ; cuantas veces ; aciertos y total al predecir ; cuando aprendio algo por ultima vez */
W DR[4], MK[16], PES[16];
W E0, E1, E2;
T LC[448], LE[1344], LU[448], LN[448];
T DI[1024], DE[1024], CO[1024], NCO;   /* recorrido en la imaginacion: distancia + 1 ; de donde viene << 4 | boton ; la cola */
T PG[36], PM[1152];
W NJ, NJB;                 /* la pose mas cercana desde la que un boton lo lleva a un lugar que no conoce (+ 1), y ese boton */
W HV[16];
T TV[16];           /* que cosas, llevando que, hicieron algo alguna vez ; y con lo que sabe ahora */
W NP[18], DN[18], NF, NO;  /* la pose mas cercana con cada cosa adelante (+ 1) y a cuanto ; la mas cercana desde donde se ve algo nuevo ; donde dejar algo */
W PA[128], PL, PI, PB;     /* el plan: botones, cuantos, por cual va ; el boton del final (0: solo llegar) */
W RB, RV, RW;              /* quien da algo: boton, delante de que (16: da igual), llevando que (16: da igual) */
W QV[12], QW[12], QB[12], QN;  /* para eso: la cadena de cosas que necesita */
W SV[16], SW[16], FV[16], FW[16], CW[16], VE[72];
W QU[16];
W NOV, NOVB, NOVV, NOVW, NOVT;      /* lo ultimo que le paso, para contarlo: 1 un boton cambio, 2 se quedo sin bateria, 3 aprendio algo, 4 casa nueva ; 5 a 7 lo que le hicieron ; con que, y cuando */
void nota(W n, W b, W v, W w) { NOV = n; NOVB = b; NOVV = v; NOVW = w; NOVT = NAC; }
W REI;                     /* lo apreto de nuevo, a ver */
W OT[16], NOT;             /* lo que dio alguna vez, aunque la ultima haya dado otra cosa: boton << 12 | delante << 8 | llevando << 4 | que dio */
W COM[12];                 /* lo que eligio sacar del medio, por nivel: no cambia de idea a mitad de camino */
W ETA, NSB, NVI, NV0;           /* cuando avanzo de verdad por ultima vez ; lugares que lleva vistos */
W MOT;                     /* por que hace lo que hace: 1 conocer los botones, 2 mirar lo que no vio, 3 probar, 4 cargar, 5 otra casa, 6 repasar, 7 cualquier cosa */
W AZ;
W azar(W n) { AZ = AZ * 1664525 + 1013904223; return (AZ >> 16) % n; }

void mente_ini() {         /* lo que trae de nacimiento: para donde es cada rumbo, y que mirar primero cuando algo cambia */
    W m;
    HAS = 0xFFFFFFFF; DR[0] = 240; DR[1] = 1; DR[2] = 16; DR[3] = 255;
    for (m = 0; m < 16; m++) {
        MK[m] = (m & 1 ? 0x600 : 0) | (m & 2 ? 0x1E0 : 0) | (m & 4 ? 0x1E : 0) | (m & 8 ? 1 : 0);
        PES[m] = 150 - (m & 1 ? 90 : 0) - (m & 2 ? 8 : 0) - (m & 4 ? 12 : 0) - (m & 8 ? 30 : 0);
    }
}
W ley(W b, W a, W ct) {    /* que va a cambiar en ese aspecto (0 mueve, 1 gira, 2 lo de adelante, 3 lo que lleva, 4 bateria, 5 casa) ; 0: nada */
    W k = b * 6 + a, i = 0, n = RN[k], w;
    k = k * 8;
    while (i < n) {
        w = RG[k + i];
        if ((ct & MK[w >> 21]) == ((w >> 10) & 0x7FF)) return w & 0x3FF;
        i++;
    }
    return 0;
}
void cand(W a, W ct, W rs) {   /* las maneras de decir lo que cambio (E0, E1, E2 ; 999: no hay) */
    W h = ct >> 9, f = (ct >> 5) & 15, l = (ct >> 1) & 15, d = rs & 255, g = (rs >> 8) & 3, n;
    E1 = 999; E2 = 999; n = (h + g) & 3;
    if (a == 0) {
        E0 = 0;
        if (d == 0) { if (rs >> 22 & 1) E1 = 0x10F; if (rs >> 23 & 1) E2 = 0x102; return; }
        n = DR[n]; E1 = 0x200 | d;
        if (d == n) E0 = 0x101;
        else if (d == ((n * 2) & 255)) E0 = 0x102;
        else if (d == ((256 - n) & 255)) E0 = 0x10F;
        else { E0 = 999; if (d != 1 && d != 2 && d != 254 && d != 255 && d != 16 && d != 32 && d != 224 && d != 240) { E1 = 999; E2 = 0x3FF; } }
    } else if (a == 1) { E0 = g ? 0x100 | g : 0; E1 = 0x200 | n; }
    else if (a == 2) { n = (rs >> 10) & 31; E0 = n == f ? 0 : 999; E1 = n == l ? 0x100 : 999; E2 = 0x200 | n; }
    else if (a == 3) { n = (rs >> 15) & 15; E0 = n == l ? 0 : 999; E1 = n == f && f ? 0x100 : 999; E2 = 0x200 | n; }
    else if (a == 4) E0 = (rs >> 19) & 3;
    else E0 = (rs >> 21) & 1;
}
W aprende(W b, W a) {      /* las leyes mas simples que explican lo que paso con ese boton ; -> cuanto cuesta decirlas, mas lo que no explican */
    W i, n = 0, j, k, m, v, s, e, mal, mejor, cual, ct, kk = b * 6 + a, q, z, r = 0;
    for (i = 0; i < NCX; i++) {
        if ((CX[i] >> 11) != b || CU[i] < DES || CU[i] >= HAS) continue;
        v = CR[i];
        if (a < 5 && (v & 0x200000)) continue;             /* (paso a otra casa: lo demas no dice nada) */
        if (a == 2 && ((v >> 10) & 31) == 31) continue;    /* (se movio: lo de adelante lo dice el mapa) */
        ct = CX[i] & 0x7FF; cand(a, ct, v);
        if (a != 1) ct = (ct & 0x1FF) | (((ct >> 9) + (v >> 8)) & 3) << 9;
        LC[n] = ct; k = n * 3; LE[k] = E0; LE[k + 1] = E1; LE[k + 2] = E2; LU[n] = E0 != 0; LN[n] = v >> 24 ? v >> 24 : 1; n++;
    }
    RN[kk] = 0;
    while (RN[kk] < 8) {
        j = 0;
        while (j < n && !LU[j]) j++;
        if (j == n) break;
        mejor = 0; cual = 0;
        for (k = 0; k < 3; k++) {
            e = LE[j * 3 + k];
            if (e == 999 || e == 0) continue;
            for (m = 0; m < 16; m++) {
                q = MK[m]; v = LC[j] & q; s = 20; mal = 0; z = 0;
                for (i = 0; i < n; i++) {
                    if ((LC[i] & q) == v) {
                        if (LE[z] == e || LE[z + 1] == e || LE[z + 2] == e) s = s + LU[i];
                        else if (FAL && LE[z] == 0) mal = mal + LN[i];     /* (no hizo nada: puede haber fallado) */
                        else { mal = 999; break; }
                    }
                    z = z + 3;
                }
                s = s * 16 + PES[m] - k;
                if (mal < 20) { s = s - mal * 10; if (s > mejor) { mejor = s; cual = m << 21 | v << 10 | e; } }
            }
        }
        if (!mejor) { LU[j] = 0; continue; }
        RG[kk * 8 + RN[kk]] = cual; RN[kk]++;
        m = cual >> 21; q = MK[m]; v = (cual >> 10) & 0x7FF; e = cual & 0x3FF;
        r = r + 10 + (m & 1 ? 9 : 0) + (m & 2 ? 4 : 0) + (m & 4 ? 4 : 0) + (m & 8 ? 4 : 0);
        for (i = 0; i < n; i++) if ((LC[i] & q) == v) {
            z = i * 3;
            if (LE[z] == e || LE[z + 1] == e || LE[z + 2] == e) LU[i] = 0;
            else if (LN[i]) { r = r + 4 * LN[i]; LN[i] = 0; }
        }
    }
    return r;
}
void aprende_todo(W b) { W a; for (a = 0; a < 6; a++) aprende(b, a); }
W cuesta(W b, W d, W h) { /* cuanto cuesta decir las leyes de lo que paso entre d y h */
    W a, n = 0;
    DES = d; HAS = h;
    for (a = 0; a < 6; a++) n = n + aprende(b, a);
    DES = 0; HAS = 0xFFFFFFFF;
    return n;
}
void olvida(W b) {         /* ese boton ahora hace otra cosa: lo que sabia no vale */
    W i, j = 0;
    for (i = 0; i < NCX; i++) if ((CX[i] >> 11) != b) { CX[j] = CX[i]; CR[j] = CR[i]; CU[j] = CU[i]; j++; }
    NCX = j; US[b] = 0; NU[b] = 0; SU[b] = 0; nota(1, b, 0, 0); b = b * 8;
    for (i = 0; i < 8; i++) PR[b + i] = 0;
}
void mira() {              /* lo que ve va al mapa: libre hasta lo que tiene adelante */
    W c = S[1] * 16 + S[0], d = DR[S[2] & 3], i;
    if (MA[c] == 0) { MA[c] = 1; MO[c] = 1; NVI++; }
    MT[c] = NAC;
    for (i = 1; i <= S[3]; i++) {
        c = (c + d) & 255;
        MA[c] = i == S[3] ? S[4] + 1 : 1; MT[c] = NAC;
        if (MO[c] == 0) { MO[c] = MA[c]; NVI++; }
    }
}
W busca_cx(W k) { W i; for (i = 0; i < NCX; i++) if (CX[i] == k) return i; return 999; }
W predicho(W b, W f, W q) {     /* lo que espera, en el mismo formato que CR (si no sabe que hay adelante: f = 99, no opina de lo que depende) */
    W ct = (S[2] << 9) | (S[6] << 1), g, h, e, r, d, l = S[6];
    g = ley(b, 1, ct | (f & 15) << 5 | q);
    h = g == 0 ? S[2] : g < 0x200 ? (S[2] + g) & 3 : g & 3;
    ct = (h << 9) | (f & 15) << 5 | l << 1 | q;
    e = ley(b, 0, ct); d = DR[h];
    d = e == 0 ? 0 : e == 0x101 ? d : e == 0x102 ? (d * 2) & 255 : e == 0x10F ? 256 - d : e == 0x3FF ? 77 : e & 255;
    if ((e == 0x102 || e == 0x10F) && MA[(S[1] * 16 + S[0] + d) & 255] > 1) d = 0;   /* (ahi hay algo) */
    r = (d & 255) | ((h - S[2]) & 3) << 8;
    if (d) r = r | 31 << 10;
    else { e = ley(b, 2, ct); r = r | (e == 0 ? f & 15 : e == 0x100 ? l : e & 15) << 10; }
    e = ley(b, 3, ct); r = r | (e == 0 ? l : e == 0x100 ? f & 15 : e & 15) << 15;
    return r | ley(b, 4, ct) << 19 | ley(b, 5, ct) << 21;
}
W efecto(W i) {            /* lo que le paso esa vez, ¿cambio algo ademas del lugar? */
    W r = CR[i], f = (r >> 10) & 31;
    return ((r >> 15) & 15) != ((CX[i] >> 1) & 15) || (f != 31 && f != ((CX[i] >> 5) & 15)) || ((r >> 19) & 1) || ((r >> 21) & 1);
}
W entiende(W b) {          /* compara con lo que esperaba, y aprende ; -> 1 si paso lo que esperaba */
    W c0 = A0[1] * 16 + A0[0], c = S[1] * 16 + S[0], g, f, q, d, r, k, i, e, nada, otra, v, z, lej, tap, n0, nul;
    if (S[7] != A0[7]) { for (i = 0; i < 256; i++) { MA[i] = 0; MO[i] = 0; MT[i] = 0; MJ[i] = 0; } nota(4, 0, 0, 0); }
    if (A0[5] == 0) {      /* sin bateria nada anda, hasta que alguien lo levanta, lo carga y le acomoda la casa */
        if (S[5]) { NMU++; MUERE = 1; NSB = NAC; nota(2, 0, 0, 0); for (i = 0; i < 256; i++) if (MO[i]) MA[i] = MO[i]; }
        mira(); return 0;
    }
    g = (S[2] - A0[2]) & 3; d = (c - c0) & 255; US[b]++; otra = S[7] != A0[7];
    if (otra) { g = 0; d = 0; }
    if (g == 0) { f = A0[3] == 1 ? A0[4] : 0; q = A0[3] == 2; }
    else if (d) { f = 0; q = 0; }
    else { f = S[3] == 1 ? S[4] : 0; q = S[3] == 2; }
    v = S[3] == 1 ? S[4] : 0;
    k = b << 11 | A0[2] << 9 | f << 5 | A0[6] << 1 | q; i = busca_cx(k);
    lej = d && d != 1 && d != 2 && d != 254 && d != 255 && d != 16 && d != 32 && d != 224 && d != 240;
    if (i != 999 && d && (CR[i] & 255) && (CR[i] & 255) != d && d != DR[S[2]]) lej = 1;      /* (a cada vez otro lugar) */
    tap = d == 0 && !otra ? (MA[(c0 - DR[S[2]]) & 255] > 1) << 22 | (MA[(c0 + 2 * DR[S[2]]) & 255] > 1) << 23 : 0;      /* que habia atras, y dos lugares adelante */
    r = (lej ? 77 : d) | g << 8 | (d ? 31 : v) << 10 | S[6] << 15 | (S[5] > A0[5] ? 1 : 0) << 19 | otra << 21;
    nada = d == 0 && g == 0 && v == f && S[6] == A0[6] && S[5] <= A0[5];
    for (i = 0; i < 8; i++) { z = S[i]; S[i] = A0[i]; A0[i] = z; }       /* (lo que esperaba, desde donde estaba) */
    e = predicho(b, f, q);
    for (i = 0; i < 8; i++) { z = S[i]; S[i] = A0[i]; A0[i] = z; }
    if (otra) e = e & 0x200000 ? r : e;
    if (nada && (e & 255) && (e & 255) != 77) { z = (c0 + e) & 255; if (MA[z] == 0) MA[z] = 17; }   /* (iba a un lugar que no conoce, y no pudo) */
    NTO++; if (NTO > 200) { NTO = 100; NBI = NBI / 2; }
    i = busca_cx(k);
    if (lej) MJ[(c0 + DR[A0[2]]) & 255] = c + 1;
    mira();
    n0 = nada;
    if (r == e && !nada) { v = b * 8 + (f >> 1); PR[v] = PR[v] | 1 << ((f & 1) * 16 + A0[6]); NBI++; SU[b] = 0; if (i != 999 && CR[i] >> 24 == 0) { CU[i] = NAC; return 1; } }
    if (r == e && nada) NBI++;
    v = b * 8 + (f >> 1);
    if (i != 999) {
        z = CR[i]; n0 = z >> 24; z = z & 0x3FFFFF;
        nul = (z & 0x3FF) == 0 && ((z >> 15) & 15) == A0[6] && ((z >> 10) & 31) == f && (z >> 19 & 1) == 0 && z >> 21 == 0;      /* (lo que sabia: no hacia nada) */
        if (nada && !nul) {              /* hacia algo, y esta vez nada: de nuevo, a ver ; si se repite, es asi */
            n0++; CR[i] = CR[i] + 0x1000000;
            if (n0 < (FAL ? 3 : 2)) { REI = b; return 0; }
        } else if (nada) n0 = n0 < 15 ? n0 + 1 : 15;
        else {
            if (n0 && (nul ? n0 < 4 : z == r) && (r & 255) != ((256 - DR[S[2]]) & 255) && (r & 255) != ((2 * DR[S[2]]) & 255)) FAL++;     /* (habia fallado) */
            if (!nul && z != r) {
                SU[b]++; z = (z >> 15) & 15; if (z && z != A0[6]) { OT[NOT & 15] = b << 12 | f << 8 | A0[6] << 4 | z; NOT++; }
                if (SU[b] >= 2) { olvida(b); i = 999; NSA = NAC; }
            }
            n0 = 0;
        }
    }
    if (i == 999) {
        if (NCX == 448) {                /* lleno: se va lo mas viejo que no cambio nada */
            z = 0; v = 0;
            for (i = 0; i < NCX; i++) { d = NAC - CU[i]; if (((CR[i] >> 15) & 15) == ((CX[i] >> 1) & 15) && (CR[i] >> 19) == 0) d = d + 100000; if (d >= v) { v = d; z = i; } }
            NCX--; CX[z] = CX[NCX]; CR[z] = CR[NCX]; CU[z] = CU[NCX];
        }
        i = NCX; NCX++; CX[i] = k; US[b] = US[b] ? US[b] : 1;
    }
    v = b * 8 + (f >> 1); if (!nada || !FAL || n0 > 1 || f == 0) PR[v] = PR[v] | 1 << ((f & 1) * 16 + A0[6]);
    CR[i] = r | tap | n0 << 24; CU[i] = NAC;
    if (efecto(i)) { if (!(HV[f] >> A0[6] & 1)) { NSB = NAC; if (!otra) nota(3, b, f, A0[6]); } HV[f] |= 1 << A0[6]; }
    if (r != e) {
        if (US[b] > 15) {
            if (!T0[b]) T0[b] = NAC;
            v = 0;
            for (i = 0; i < NCX; i++) if ((CX[i] >> 11) == b && CU[i] >= T0[b]) v++;
            z = v < 2 ? 9999 : cuesta(b, 0, T0[b]) + cuesta(b, T0[b], 0xFFFFFFFF) + 3;
            if (z < cuesta(b, 0, 0xFFFFFFFF)) {        /* es mas corto decir que cambio: lo de antes no vale */
                v = 0;
                for (i = 0; i < NCX; i++) if ((CX[i] >> 11) != b || CU[i] >= T0[b]) { CX[v] = CX[i]; CR[v] = CR[i]; CU[v] = CU[i]; v++; }
                NCX = v; z = b * 8; for (i = 0; i < 8; i++) PR[z + i] = 0;
                US[b] = 2; SU[b] = 0; T0[b] = 0; aprende_todo(b); nota(1, b, 0, 0);
            }
        } else aprende_todo(b);
        if (!nada) NSA = NAC;
    } else if (T0[b] && NAC > T0[b] + 60) T0[b] = 0;
    return r == e;
}
/* --- imaginar: por donde puede ir, con lo que sabe de sus botones --- */
void prepara(W l) {
    W b, h, f, i, e;
    for (b = 1; b <= NB; b++) for (h = 0; h < 4; h++) {
        e = ley(b, 1, h << 9 | l << 1); PG[b * 4 + h] = e == 0 ? h : e < 0x200 ? (h + e) & 3 : e & 3;
        i = b << 7 | h << 5;
        for (f = 0; f < 32; f++) PM[i + f] = ley(b, 0, h << 9 | (f >> 1) << 5 | l << 1 | (f & 1));
    }
}
void recorre(W atr) {      /* desde donde esta ; atr: como si lo que sabe sacar del medio ya no estuviera */
    W i, j, p, c, h, b, n, f, h2, e, c2, d;
    for (i = 0; i < 1024; i++) DI[i] = 0;
    NJ = 0;
    prepara(S[6]);
    p = (S[1] * 16 + S[0]) * 4 + S[2]; DI[p] = 1; CO[0] = p; NCO = 1; i = 0;
    j = 0;
    while (1) {
        while (i < NCO) {
            p = CO[i]; i++; c = p >> 2; h = p & 3;
            for (b = 1; b <= NB; b++) {
                h2 = PG[b * 4 + h]; d = DR[h2]; n = MA[(c + d) & 255]; c2 = c;
                if (n && n < 17) {
                    f = (n - 1) * 2;
                    if (n == 1) { if (MA[(c + d + d) & 255] > 1) f = 1; }
                    e = PM[b << 7 | h2 << 5 | f];
                    if (e) {
                        if (e == 0x101) c2 = c + d; else if (e == 0x102) c2 = c + d + d; else if (e == 0x10F) c2 = c - d;
                        else if (e == 0x3FF) { c2 = MJ[(c + d) & 255]; if (c2 == 0) { if (!NJ) { NJ = p + 1; NJB = b; } continue; } c2--; }
                        else c2 = c + e;
                        c2 = c2 & 255;
                        if (e != 0x101 && MA[c2] != 1) { if (!NJ && MA[c2] == 0 && e != 0x10F) { NJ = p + 1; NJB = b; } continue; }
                    }
                }
                n = c2 * 4 + h2;
                if (DI[n] == 0) { DI[n] = DI[p] + 1; DE[n] = p << 4 | b; CO[NCO] = n; NCO++; }
            }
        }
        if (!atr) return;
        b = NCO;           /* (ya no llega a ningun lado mas: ¿que puede sacar del medio?) */
        while (j < b) {
            p = CO[j]; j++; c = ((p >> 2) + DR[p & 3]) & 255; n = MA[c];
            if (n < 2) continue;
            if (n < 17 && QU[n - 1]) { n = c * 4 + (p & 3); if (DI[n] == 0) { DI[n] = DI[p] + 12; DE[n] = p << 4 | 15; CO[NCO] = n; NCO++; } }
        }
        if (b == NCO) return;
    }
}
W PAR;                     /* lo que mas hay en la casa (+ 1): las paredes */
W pasa(W c) { W n = MA[c & 255]; return n != PAR; }
W tapa(W c) {              /* dejar algo en c, ¿corta el paso, o tapa algo? (alrededor tiene que quedar todo unido) */
    W h, n = 0, a, d;
    for (h = 0; h < 4; h++) { a = DR[h]; d = DR[(h + 1) & 3]; if (pasa(c + a)) { n++; if (MA[(c + a) & 255] == 1 && MA[(c + d) & 255] == 1 && MA[(c + a + d) & 255] == 1) n--; } }
    return n > 1;
}
void cerca() {             /* de todo lo que recorrio: lo mas cercano de cada cosa */
    W i, p, c, d, n, v;
    for (i = 0; i < 18; i++) { NP[i] = 0; DN[i] = 999; }
    NF = 0; NO = 0;
    for (i = 0; i < NCO; i++) {
        p = CO[i]; d = DR[p & 3]; c = ((p >> 2) + d) & 255; n = MA[c]; v = n ? n - 1 : 16; if (n == 17) continue;
        if (DI[p] < DN[v]) { DN[v] = DI[p]; NP[v] = p + 1; }
        if (n == 1) {
            if (!NO && !tapa(c)) NO = p + 1;
            if (!NF || DI[p] < DI[NF - 1]) { while (MA[c] == 1) c = (c + d) & 255; if (MA[c] == 0) NF = p + 1; }
        } else if (n == 0 && (!NF || DI[p] < DI[NF - 1])) NF = p + 1;
    }
}
W donde(W b, W v, W lug) {  /* la pose mas cercana desde la que ese boton (que puede girar antes) queda delante de v, o de ese lugar (+ 1) ; + 1 */
    W i, p, c, x = 99999, r = 0;
    for (i = 0; i < NCO; i++) {
        p = CO[i]; if (DI[p] >= x) continue;
        c = ((p >> 2) + DR[b ? PG[b * 4 + (p & 3)] : p & 3]) & 255;
        if (lug ? c == lug - 1 : MA[c] == v + 1) { x = DI[p]; r = p + 1; }
    }
    return r;
}
W hasta(W p) {             /* arma el camino hasta esa pose ; -> 0, o el lugar de lo primero que hay que sacar del medio (+ 1) */
    W n = 0, q = p, i, b, z = 0;
    while (DI[q] != 1 && n < 127) { b = DE[q] & 15; if (b == 15) z = (q >> 2) + 1; PA[n] = b; n++; q = DE[q] >> 4; }
    for (i = 0; i + i + 1 < n; i++) { b = PA[i]; PA[i] = PA[n - 1 - i]; PA[n - 1 - i] = b; }
    PL = n; PI = 0;
    return z;
}
/* --- que da que: preguntas a las leyes --- */
W cuando(W b, W l, W x) { /* una vez que ese boton, llevando l (16: da igual), saco del medio una x (0: cualquier cosa) -> que cosa era ; 0: nunca */
    W i, f, r;
    for (i = 0; i < NCX; i++) {
        if ((CX[i] >> 11) != b) continue;
        f = (CX[i] >> 5) & 15; r = CR[i];
        if (f && (x == 0 || f == x) && (l == 16 || ((CX[i] >> 1) & 15) == l) && ((r >> 10) & 31) == 0 && ((r >> 15) & 15) != f) return f;
    }
    return 0;
}
W quien(W a, W que, W x) { /* a 3: lo que deja llevando x ; a 2: lo que saca x del medio ; a 4: lo que carga ; a 5: lo que lleva a otra casa ; que 1: soltar ; -> cuanto cuesta (999: nadie) */
    W b, i, k, w, m, e, f, l, c, mejor = 999, si;
    for (b = 1; b <= NB; b++) {
        k = b * 6 + a;
        for (i = 0; i < RN[k]; i++) {
            w = RG[k * 8 + i]; m = w >> 21; e = w & 0x3FF; f = m & 2 ? (w >> 15) & 15 : 16; l = m & 4 ? (w >> 11) & 15 : 16;
            if (a == 3) {
                if (que) si = e == 0x200 && (f == 0 || f == 16);
                else { si = e == (0x200 | x) || (e == 0x100 && (f == x || f == 16)); if (e == 0x100) f = x; }
            } else if (a == 2) { si = f == x && (e == 0x200 || (e == 0x100 && l == 0)); if (f == 16 && e == 0x200) { si = cuando(b, l, x) != 0; f = x; } }
            else si = e == 1;
            if (!si) continue;
            c = (f < 16 ? DN[f] : 1) + (l == 16 || l == S[6] ? 0 : l == 0 ? 4 : 15) + 2;
            if (c > 999) c = 998;
            if (c < mejor) { mejor = c; RB = b; RV = f; RW = l; }
        }
    }
    if (mejor == 999 && a == 3 && !que) for (i = 0; i < 16; i++) if (OT[i] && (OT[i] & 15) == x) { RB = OT[i] >> 12; RV = (OT[i] >> 8) & 15; RW = (OT[i] >> 4) & 15; return DN[RV] > 980 ? 998 : DN[RV] + 20; }
    return mejor;
}
W resuelve(W b, W v, W w) {  /* como llegar a apretar b delante de v llevando w ; deja el plan de lo primero que hay que hacer ; -> cuanto cuesta, o 0 si no sabe como */
    W lug = 0, p, o, i, extra = 0;
    QN = 0;
    while (QN < 10) {
        QB[QN] = b; QV[QN] = lug ? MA[lug - 1] - 1 : v; QW[QN] = w; QN++;
        recorre(0); cerca(); o = 0; p = 0;
        if (v == 16) p = CO[0] + 1;
        else if (v == 17) p = NF;
        else if (v == 18) p = NO;
        else if (v == 19) { p = NJ; b = NJB; }
        else p = donde(b, v, lug);
        if (!p) {          /* no llega: ¿y si saca algo del medio? */
            for (i = 1; i < 16; i++) QU[i] = quien(2, 0, i) < 999 ? 1 : 0;
            recorre(1); cerca();
            p = v == 17 ? NF : v == 18 ? NO : v == 19 ? NJ : donde(b, v, lug); if (v == 19) b = NJB;
            if (!p) return 0;
            o = hasta(p - 1);
            if (!o) return 0;
            if (COM[QN] && MA[COM[QN] - 1] > 1 && MA[COM[QN] - 1] < 17) o = COM[QN];
            COM[QN] = o;
            i = (MA[o - 1] - 1) & 15;
            if (quien(2, 0, i) == 999) return 0;
            if (QN > 1 && lug == o) return 0;
            b = RB; lug = o; v = i; w = RW; extra = extra + 12; continue;
        }
        if (w < 16 && w != S[6]) {
            if (w == 0) {          /* soltar lo que lleva */
                if (quien(3, 1, 0) == 999) return 0;
                QB[QN] = RB; QV[QN] = 0; QW[QN] = S[6]; QN++;
                if (!NO) NO = NP[0];
                if (!NO) return 0;
                hasta(NO - 1); PB = RB; return PL + 1 + extra + 6;
            }
            if (quien(3, 0, w) == 999) return 0;
            b = RB; v = RV; w = RW; lug = 0; extra = extra + 12; continue;
        }
        hasta(p - 1); PB = b; return PL + 1 + extra;
    }
    return 0;
}
/* --- que hacer: lo elige el --- */
W probado(W b, W v, W w) { return PR[b * 8 + (v >> 1)] >> ((v & 1) * 16 + w) & 1; }
void balance() {           /* que cosas ya entiende y cuales no */
    W b, v, w, i, k, r, m, f, l, a, e;
    for (i = 0; i < 16; i++) { SV[i] = 0; SW[i] = 0; FV[i] = 0; FW[i] = 0; TV[i] = 0; }
    for (i = 0; i < NCX; i++) if (efecto(i)) TV[(CX[i] >> 5) & 15] |= 1 << ((CX[i] >> 1) & 15);
    for (b = 1; b <= NB; b++) {
        FB[b] = 0;
        for (v = 0; v < 16; v++) { r = PR[b * 8 + (v >> 1)] >> ((v & 1) * 16) & 0xFFFF; w = 0; while (r) { if (r & 1) { FV[v]++; if (v) { FW[w]++; FB[b]++; } } r = r >> 1; w++; } }
        for (a = 0; a < 6; a++) {
            k = b * 6 + a;
            for (i = 0; i < RN[k]; i++) {
                r = RG[k * 8 + i]; m = r >> 21; e = r & 0x3FF; f = (r >> 15) & 15; l = (r >> 11) & 15;
                if (a == 1 || (a == 0 && e == 0x10F)) continue;
                if ((m & 2) && f) { SV[f] = 1; if ((m & 4) && a) SW[l] = 1; }
            }
        }
    }
}
W interes(W b, W v, W w) {
    W mov = RN[b * 6] || RN[b * 6 + 1], hace = RN[b * 6 + 2] || RN[b * 6 + 3] || RN[b * 6 + 4] || RN[b * 6 + 5], n, x, y;
    if (probado(b, v, w)) return 0;
    if (RN[b * 6 + 1] && !RN[b * 6] && !hace && US[b] > 3) return 0;      /* (solo gira) */
    if (v == 0) return w == 0 ? 16 : mov ? 0 : hace ? 3 : 8;
    x = SV[v] ? 0 : 24 / (2 + FV[v]);
    y = w == 0 ? 2 : SW[w] ? 0 : 24 / (2 + FW[w]);
    n = (x + 2) * (y + 2) / 4;
    if ((PR[b * 8 + (v >> 1)] >> ((v & 1) * 16) & 0xFFFF) == 0) n = n + 4;
    if (!mov && !hace) n = n + 12 / (2 + FB[b]);
    if (mov && w) n = n / 3;
    if (v == w) n = n / 2;
    if ((HV[v] & ~TV[v]) >> w & 1) n = n + 20;       /* (antes eso hacia algo, con un boton que cambio) */
    return n ? n : 1;
}
W vetado(W k) { return VE[k >> 5] >> (k & 31) & 1; }
W GB, GV, GW, GM, GA, GT, VT, VN;      /* la meta que eligio: boton, delante de que, llevando que ; por que ; si sigue ; hasta cuando insiste ; (los vetos: cuando se borran) */
W CN[17];
void veta(W m, W b, W v, W w) { W z = m == 2 ? (v == 19 ? 3 : 1) : m == 5 ? 2 : b << 8 | v << 4 | w; VE[z >> 5] = VE[z >> 5] | 1 << (z & 31); }
W elige() {                /* -> 1 si eligio una meta */
    W b, v, w, n, t, mejor, z, atr;
    for (b = 1; b <= NB; b++) if (US[b] < 2) { GB = b; GV = 16; GW = 16; GM = 1; return 1; }
    if (VN != NSA || NAC > VT) { for (z = 0; z < 72; z++) VE[z] = 0; VN = NSA; VT = NAC + 60; }
    for (z = 0; z < 17; z++) CN[z] = 0;
    for (z = 0; z < 256; z++) if (MA[z] && MA[z] < 17) CN[MA[z] - 1]++;
    PAR = 2;
    for (z = 1; z < 16; z++) if (CN[z] > CN[PAR - 1]) PAR = z + 1;
    balance();
    mejor = 99999;
    for (atr = 0; atr < 2; atr++) {
        if (atr) { for (z = 1; z < 16; z++) QU[z] = quien(2, 0, z) < 999 ? 1 : 0; }
        recorre(atr); cerca();
        for (w = 0; w < 16; w++) CW[w] = w == S[6] ? 0 : w == 0 ? (quien(3, 1, 0) < 999 ? 4 : 999) : quien(3, 0, w);
        for (b = 1; b <= NB; b++) for (v = 0; v < 16; v++) {
            if (DN[v] == 999) continue;
            for (w = 0; w < 16; w++) {
                if (CW[w] >= 999) continue;
                if (w == v && w && w != S[6] && CN[v] < 2) continue;
                n = interes(b, v, w);
                if (n == 0) continue;
                if (vetado(b << 8 | v << 4 | w)) continue;
                t = (DN[v] + CW[w] + 6) * 64 / n;
                if (t < mejor) { mejor = t; GB = b; GV = v; GW = w; GM = 3; }
            }
        }
        if (NF && !vetado(1)) { t = (DI[NF - 1] + 6) * 64 / (atr ? IFX : IFR); if (t <= mejor) { mejor = t; GB = 0; GV = 17; GW = 16; GM = 2; } }
        if (NJ && !vetado(3)) { t = (DI[NJ - 1] + 6) * 64 / IFR; if (t <= mejor) { mejor = t; GB = NJB; GV = 19; GW = 16; GM = 2; } }
        if (!vetado(2) && quien(5, 0, 0) < 999) { z = DN[RV < 16 ? RV : 0]; t = (z + 12) * 64 / ISA; if (z < 999 && t <= mejor) { mejor = t; GB = RB; GV = RV; GW = RW; GM = 5; } }
        if (mejor < UMB) break;
    }
    return mejor < 99999;
}
W hambre() {               /* si sigue con el plan, ¿le queda para volver a cargar? -> 1 si cambio el plan por ir a cargar */
    W x = PL, d, b, v, w, z;
    if (!MUERE || S[5] > 87) return 0;
    if (NAC > NSB + 250) return 0;    /* (trabado: que se acabe, y que le acomoden la casa) */
    recorre(0); cerca();
    if (quien(4, 0, 0) == 999) return 0;
    d = RV < 16 ? DN[RV] : 1;
    if (d > 900) { for (z = 1; z < 16; z++) QU[z] = quien(2, 0, z) < 999 ? 1 : 0; recorre(1); cerca(); quien(4, 0, 0); d = RV < 16 ? DN[RV] : 1; }
    if (d > 900 || S[5] >= 2 * x + d + 12) return 0;
    b = RB; v = RV; w = RW;
    return resuelve(b, v, w) != 0;
}
W repasa() {               /* no se le ocurre nada nuevo: vuelve a mirar lo que hace mas que no ve, o a hacer algo que sabe ; si pasa mucho sin aprender, prueba todo de nuevo */
    W i, v = 0, c = 0, n;
    MOT = 6; QN = 0;
    if (NAC - NSA > 150) { for (i = 0; i < 72; i++) PR[i] = 0; NSA = NAC; for (i = 0; i < 16; i++) { FV[i] = 0; FW[i] = 0; } }
    recorre(0);
    for (i = 0; i < NCO; i++) { n = ((CO[i] >> 2) + DR[CO[i] & 3]) & 255; if (MA[n] > 1 && NAC - MT[n] > v) { v = NAC - MT[n]; c = CO[i] + 1; } }
    if (v > 40 && c) { hasta(c - 1); if (PL) { PL--; PB = PA[PL]; return 1; } }
    MOT = 7; PL = 0; PI = 0; PB = azar(NB) + 1; return 1;
}
W decide() {               /* -> que boton apretar ahora */
    W b, c, i;
    if (S[5] == 0) { PL = 0; PB = 0; PI = 0; GA = 0; return 1; }
    if (REI) { b = REI; REI = 0; return b; }
    for (i = 0; i < 12; i++) {
        if (PI < PL) { b = PA[PI]; PI++; return b; }
        if (PB) { b = PB; PB = 0; if (QN < 2 && MOT == GM) GA = 0; else ETA = 1; return b; }
        PL = 0; PI = 0;
        if (GA && GV == 17 && MOT == 2 && QN < 2 && GT & 0x80000000) GA = 0;      /* (ya miro) */
        if (GA && NAC > (GT & 0x7FFFFFFF)) { veta(GM, GB, GV, GW); GA = 0; }
        if (!GA) {
            if (!elige()) { repasa(); continue; }
            GA = 1; GT = 0; for (c = 0; c < 12; c++) COM[c] = 0;
        }
        c = resuelve(GB, GV, GW); MOT = GM;
        if (!c) { veta(GM, GB, GV, GW); GA = 0; PL = 0; PB = 0; continue; }
        if (!GT) GT = NAC + 4 * c + 30;
        if (hambre()) { MOT = 4; continue; }
        if (MOT != 4) { resuelve(GB, GV, GW); if (GM == 2 && QN < 2) { GT = GT | 0x80000000; if (PL == 0) { GA = 0; veta(2, 0, 17, 16); } } }
    }
    MOT = 7; PL = 0; PB = 0; QN = 0;
    return azar(NB) + 1;
}
/* ETA:  lo ultimo que apreto era para conseguir algo que le hacia falta */
void siguio(W bien) {
    W nada = S[0] == A0[0] && S[1] == A0[1] && S[2] == A0[2] && S[3] == A0[3] && S[4] == A0[4] && S[6] == A0[6] && S[7] == A0[7] && S[5] <= A0[5];
    if (S[7] != A0[7] || NVI != NV0) { NSB = NAC; NV0 = NVI; }
    if (ETA && nada && !REI) { if (GA) veta(GM, GB, GV, GW); GA = 0; }
    ETA = 0;
    if (!bien) { PL = 0; PI = 0; PB = 0; }
}
/* ===== un mundo inventado: casas, una atras de otra.  Nada de esto lo sabe el robot: el solo recibe los ocho numeros ===== */
/* cosas: 1 pared, 2 cargador, 3 salida, 4 puerta y 5 su llave, 6 puerta y 7 su llave, 8 roca y 9 pico, 10 agua, 11 portal, 12 maquina (con 13, mineral, da un pico) */
W WM[256], WO[256];        /* la casa de verdad ; y como estaba al entrar */
W WC[16], WI[16];          /* que numero ve por cada cosa ; y al reves */
W WB[9];                   /* que hace cada boton: 1 avanza, 2 derecha, 3 izquierda, 4 agarra, 5 suelta, 6 usa, 7 nada, 8 salta, 9 retrocede, 10 agarra o suelta */
W WX, WH, WZ, WZH, WE, WL, WN, WQ, WG, WP[4];  /* lugar, rumbo ; donde empezo ; bateria, lleva, casa, sin bateria, la llave se gasta, portales */
W WT[6], CC[6], RNG, NPH, PH[6], DES0;  /* en que orden aparecen los obstaculos ; paredes ; azar ; acciones de las ultimas casas */
W wa(W n) { RNG = RNG * 1664525 + 1013904223; return (RNG >> 16) % n; }
void w_mezcla(W n) { W i, j, t; for (i = n; i > 1; i--) { j = wa(i) + 1; t = WB[i]; WB[i] = WB[j]; WB[j] = t; } }
W w_lugar(W a, W b) {      /* un lugar libre entre esas columnas, que no tape un paso ; 0: no hay */
    W n, c, h, k, x;
    for (n = 0; n < 200; n++) {
        x = a + wa(b - a + 1); c = (1 + wa(9)) * 16 + x;
        if (WM[c]) continue;
        k = 0;
        for (h = 0; h < 4; h++) if (WM[c + DR[h] & 255] == 0) k++;
        for (h = 0; h < 6; h++) if (CC[h] && (CC[h] == c - 1 || CC[h] == c + 1)) k = 0;
        if (k > 2) return c;
    }
    return 0;
}
W w_enpared(W a, W b) {    /* un pedazo de pared de afuera entre esas columnas */
    W n, c, x;
    for (n = 0; n < 200; n++) {
        x = a + wa(b - a + 1);
        if (a == 1 && wa(3) == 0) c = (1 + wa(9)) * 16; else if (b == 14 && wa(3) == 0) c = (1 + wa(9)) * 16 + 15;
        else c = x + wa(2) * 160;
        x = c < 16 ? c + 16 : c >= 160 ? c - 16 : (c & 15) ? c - 1 : c + 1;
        if (WM[c] == 1 && WM[x] == 0) return c;
    }
    return 0;
}
W w_casa() {               /* arma una casa: piezas en fila, cada una cerrada por algo ; 1 si salio bien */
    W i, k, n, c, y, a, b, t, lado, ok = 1, sal = 0;
    for (i = 0; i < 256; i++) WM[i] = i < 16 || (i >= 160 && i < 176) || (i < 176 && ((i & 15) == 0 || (i & 15) == 15)) ? 1 : 0;
    for (i = 0; i < 6; i++) CC[i] = 0;
    for (i = 0; i < 4; i++) WP[i] = 0;
    n = 2 + (WN > 1) + (WN > 4); lado = wa(2);       /* cuantas piezas ; empieza a la izquierda o a la derecha */
    for (k = 1; k < n; k++) { c = k * 15 / n + wa(2); y = 1 + wa(9); for (i = 1; i < 10; i++) WM[i * 16 + c] = 1; WM[y * 16 + c] = 0; CC[k] = y * 16 + c; }
    for (k = 1; k < n; k++) {
        i = lado ? n - k : k; c = CC[i];             /* la pared que sigue ; las piezas de antes van de a a b */
        if (lado) { a = (c & 15) + 1; b = 14; } else { a = 1; b = (c & 15) - 1; }
        t = k == 1 && WN < 7 ? WT[WN - 1] : WT[wa(WN < 6 ? WN : 6)];
        if (t == 0) { WM[c] = 4; y = w_lugar(a, b); WM[y] = 5; }
        else if (t == 1) { WM[c] = 6; y = w_lugar(a, b); WM[y] = 7; }
        else if (t == 2) { WM[c] = 8; y = w_lugar(a, b); WM[y] = 9; }
        else if (t == 3) { WM[c] = 10; y = 1; }
        else if (t == 4) {
            WM[c] = 1; y = w_lugar(a, b); WM[y] = 11; i = WP[0] ? 2 : 0; WP[i] = y;
            if (lado) { t = 1; while (i < 99 && WM[(c & 240) + (c & 15) - t] == 0) t++; b = (c & 15) - 1; a = (c & 15) + 1 - t; } else { t = 1; while (WM[c + t] == 0) t++; a = (c & 15) + 1; b = (c & 15) + t - 1; }
            i = w_lugar(a, b); WM[i] = 11; if (WP[2]) WP[3] = i; else WP[1] = i; if (!i) ok = 0;
        } else { WM[c] = 8; y = w_lugar(a, b); WM[y] = 13; i = w_enpared(a, b); WM[i] = 12; if (!i) ok = 0; }
        if (!y) ok = 0;
    }
    if (lado) { a = (CC[n - 1] & 15) + 1; b = 14; } else { a = 1; b = (CC[1] & 15) - 1; }
    i = w_enpared(a, b); WM[i] = 2; WZ = w_lugar(a, b); WZH = wa(4); if (!i || !WZ) ok = 0;
    if (lado) { a = 1; b = (CC[1] & 15) - 1; } else { a = (CC[n - 1] & 15) + 1; b = 14; }
    sal = w_enpared(a, b); WM[sal] = 3; if (!sal) ok = 0;
    WM[0] = 1;
    return ok;
}
void w_empieza() { WX = WZ; WH = WZH; WE = 99; WL = 0; }
void w_nueva() { W i; WN++; while (!w_casa()) { } for (i = 0; i < 256; i++) WO[i] = WM[i]; w_empieza(); PH[NPH % 6] = NAC - DES0; if (WN > 1) NPH++; DES0 = NAC; }
void w_nace(W n) {         /* el cuerpo y las reglas del mundo numero n */
    W i, j, t;
    RNG = n * 7919 + 77; wa(9); wa(9);
    for (i = 0; i < 16; i++) WC[i] = i;
    for (i = 15; i > 1; i--) { j = wa(i) + 1; t = WC[i]; WC[i] = WC[j]; WC[j] = t; }
    for (i = 0; i < 16; i++) WI[WC[i]] = i;
    NB = 0; i = wa(3);
    NB++; WB[NB] = 1; NB++; WB[NB] = 2; if (i) { NB++; WB[NB] = 3; }
    NB++; WB[NB] = 6; if (wa(3)) { NB++; WB[NB] = 4; NB++; WB[NB] = 5; } else { NB++; WB[NB] = 10; }
    NB++; WB[NB] = 8; if (NB < 8 && wa(2)) { NB++; WB[NB] = 7; } if (NB < 8 && wa(3) == 0) { NB++; WB[NB] = 9; }
    w_mezcla(NB);
    for (i = 0; i < 6; i++) WT[i] = i;
    for (i = 5; i > 0; i--) { j = wa(i + 1); t = WT[i]; WT[i] = WT[j]; WT[j] = t; }
    WG = wa(2); WN = 0; WQ = 0; NPH = 0; DES0 = 0; NAC = 0; w_nueva();
}
void w_siente() {          /* los ocho numeros */
    W c = WX, d = 0;
    while (1) { c = (c + DR[WH]) & 255; d++; if (WM[c]) break; }
    S[0] = WX & 15; S[1] = WX >> 4; S[2] = WH; S[3] = d; S[4] = WC[WM[c]]; S[5] = WE; S[6] = WC[WL]; S[7] = WN & 127;
}
void w_usa(W c) {
    W t = WM[c];
    if (t == 2) WE = 100;
    else if (t == 3) { w_nueva(); WE = 100; }
    else if ((t == 4 && WL == 5) || (t == 6 && WL == 7)) { WM[c] = 0; if (WG) WL = 0; }
    else if (t == 8 && WL == 9) WM[c] = 0;
    else if (t == 12 && WL == 13) WL = 9;
}
void w_hace(W b) {         /* aprieta ese boton en el mundo inventado */
    W t, c, d, i, h;
    if (WE == 0) {         /* sin bateria nada anda ; a la quinta alguien lo levanta, lo carga y acomoda la casa */
        WQ++;
        if (WQ >= 5) { WQ = 0; for (i = 0; i < 256; i++) WM[i] = WO[i]; w_empieza(); }
        w_siente(); return;
    }
    t = WB[b]; d = DR[WH]; c = (WX + d) & 255;
    if (t == 1) {
        if (WM[c] == 0) WX = c;
        else if (WM[c] == 11) {
            for (i = 0; i < 4; i++) if (WP[i] == c) { c = WP[i ^ 1]; break; }
            for (h = 0; h < 4; h++) if (WM[(c + DR[h]) & 255] == 0) { WX = (c + DR[h]) & 255; break; }
        }
    } else if (t == 2) WH = (WH + 1) & 3;
    else if (t == 3) WH = (WH + 3) & 3;
    else if (t == 8) { if ((WM[c] == 0 || WM[c] == 10) && WM[(c + d) & 255] == 0) WX = (c + d) & 255; }
    else if (t == 9) { if (WM[(WX - d) & 255] == 0) WX = (WX - d) & 255; }
    else if (t == 6) w_usa(c);
    else if (t == 4 || t == 5 || t == 10) {
        i = WM[c];
        if (t != 5 && WL == 0 && (i == 5 || i == 7 || i == 9 || i == 13)) { WL = i; WM[c] = 0; }
        else if (t != 4 && WL && i == 0) { WM[c] = WL; WL = 0; }
    }
    if (WE) WE--;
    w_siente();
}
void w_molesta(W t) {      /* alguien le cambia el mundo, y no le avisa: b dos botones, c el cargador de lugar, p una pared adelante, n otra casa */
    W i, j, c, k;
    if (t == 'b') { i = wa(NB) + 1; j = wa(NB) + 1; while (WB[i] == WB[j]) j = wa(NB) + 1; k = WB[i]; WB[i] = WB[j]; WB[j] = k; }
    else if (t == 'n') { w_nueva(); w_siente(); }
    else if (t == 'p') {
        c = (WX + DR[WH]) & 255; k = 0;
        for (i = 0; i < 4; i++) if (WM[(c + DR[i]) & 255] == 0) k++;
        if (WM[c] == 0 && k > 2) { WM[c] = 1; WO[c] = 1; }
    } else if (t == 'c') {
        for (i = 0; i < 176; i++) if (WM[i] == 2) { j = WZ & 15; k = j; while (WM[(WZ & 240) + k + 1] == 0) k++; while (WM[(WZ & 240) + j - 1] == 0) j--; c = w_enpared(j < 1 ? 1 : j, k); if (c) { WM[i] = 1; WO[i] = 1; WM[c] = 2; WO[c] = 2; } break; }
    }
}
/* ===== lo que se ve ===== */
T LB[80], LX, COL, HL[24], FIL;     /* la linea que se arma ; su color ; una cuenta de lo que hay en cada linea de la pantalla, para no escribir lo que no cambio */
W VEL, AFU, MUN;                    /* rapidez ; 1: el cuerpo es de verdad ; que mundo es */
void pc(W c) { if (LX < 79) { LB[LX] = COL << 24 | c; LX++; } }
#ifndef NATIVO
void tx(W p) {             /* un texto del kernel: cuatro letras por palabra */
    W w, i, c;
    while (1) { w = MEM[p]; for (i = 0; i < 4; i++) { c = w & 255; if (c == 0) return; pc(c); w = w >> 8; } p++; }
}
#endif
void pn(W n) { W d = 1; while (n / d > 9) d = d * 10; while (d) { pc(48 + n / d % 10); d = d / 10; } }
void hasta_col(W x) { COL = 7; while (LX < x) pc(32); }
void baja() {              /* termina la linea: la escribe si cambio */
    W i, h = 5381, c = 99;
    hasta_col(79);
    for (i = 0; i < 79; i++) h = h * 33 ^ LB[i];
    if (h != HL[FIL]) {
        HL[FIL] = h;
        for (i = 0; i < 79; i++) { if (LB[i] >> 24 != c) { c = LB[i] >> 24; sal(16 + c); } sal(LB[i] & 0xFFFFFF); }
        sal(23);
    }
    FIL++; LX = 0;
    if (FIL < 24) sal(10);
}
W SIM[16], SCO[16];        /* como se dibuja cada cosa, y de que color */
void simbolos() {
    SIM[0] = 0xB7; SCO[0] = 8; SIM[1] = 0x2588; SCO[1] = 7; SIM[2] = 'C'; SCO[2] = 11; SIM[3] = 'S'; SCO[3] = 10; SIM[4] = '+'; SCO[4] = 9; SIM[5] = 'k'; SCO[5] = 9;
    SIM[6] = '+'; SCO[6] = 12; SIM[7] = 'k'; SCO[7] = 12; SIM[8] = 'o'; SCO[8] = 14; SIM[9] = 'p'; SCO[9] = 14; SIM[10] = '~'; SCO[10] = 4; SIM[11] = '@'; SCO[11] = 13; SIM[12] = 'M'; SCO[12] = 15; SIM[13] = 'm'; SCO[13] = 15;
}
void cosa(W v) {           /* v: el numero que ve el robot */
    W c = COL;
    if (v > 15) { TX("algo"); return; }
    if (v == 0) { TX("nada"); return; }
    if (AFU) { COL = 11; pc(96 + v); } else { v = WI[v]; COL = SCO[v]; if (v == 1) { COL = c; TX("la pared"); } else pc(SIM[v]); }
    COL = c;
}
void hacer(W b, W v, W w) {    /* para que aprieta b delante de v llevando w, segun lo que sabe */
    W ct = (v & 15) << 5 | (w < 16 ? w : S[6]) << 1, e = ley(b, 3, ct);
    if (e == 0x100) { TX("agarrar "); cosa(v); }
    else if (v && v < 16 && (e == 0 || e == 0x200) && ley(b, 2, ct)) { TX("abrir "); cosa(v); }
    else if (e == 0x200) { TX("soltar "); cosa(w < 16 ? w : S[6]); }
    else if (e > 0x200) { TX("hacer "); cosa(e & 15); }
    else if (ley(b, 5, ct)) TX("irse a otra casa");
    else if (ley(b, 4, ct)) TX("cargarse");
    else if (ley(b, 0, ct) == 0x3FF) { TX("viajar por "); cosa(v); }
    else { TX("ver que pasa con el boton "); pn(b); if (v && v < 16) { TX(" y "); cosa(v); } if (w && w < 16) { TX(", con "); cosa(w); } }
}
void meta() {              /* que quiere, y para eso que */
    if (MOT == 1) { TX("conocer el boton "); pn(GB); }
    else if (MOT == 2) TX("ver que hay mas alla");
    else if (MOT == 4) TX("cargarse");
    else if (MOT == 6) TX("repasar lo que sabe");
    else if (MOT == 7) TX("probar cualquier cosa");
    else if (MOT == 5) TX("irse a otra casa");
    else hacer(GB, GV, GW);
}
void boton(W b) {          /* lo que sabe de un boton */
    W e;
    pn(b); pc(32);
    e = ley(b, 1, 0);
    if (RN[b * 6 + 1]) {
        if (e == 0x101) TX("gira a la derecha"); else if (e == 0x103) TX("gira a la izquierda"); else if (e == 0x102) TX("da media vuelta"); else if (e > 0x1FF) TX("mira para un lado fijo"); else TX("a veces gira");
        return;
    }
    if (RN[b * 6]) { e = RG[b * 48] & 0x3FF; if (e == 0x101) TX("avanza"); else if (e == 0x10F) TX("retrocede"); else if (e == 0x102) TX("salta"); else TX("mueve"); return; }
    if (RN[b * 6 + 3]) {
        e = 0;
        for (LX = LX; e < 8; e++) if (e < RN[b * 6 + 3] && (RG[(b * 6 + 3) * 8 + e] & 0x3FF) == 0x100) break;
        if (e < 8) TX("agarra");
        if (quien(3, 1, 0) < 999 && RB == b) { if (e < 8) TX(" o "); TX("suelta"); } else if (e == 8) TX("usa cosas");
        return;
    }
    if (RN[b * 6 + 2] || RN[b * 6 + 4] || RN[b * 6 + 5]) { TX("usa lo que tiene adelante"); return; }
    if (US[b] > 2) TX("no le encontro nada"); else TX("no sabe");
}
W habilidad(W k) {         /* la que sigue de las cosas que sabe hacer */
    W b, i, a, n, r, m, e, f, l;
    for (a = 5; a > 0; a--) {
        for (b = 1; b <= NB; b++) {
            n = a == 1 ? b * 6 : b * 6 + a;
            for (i = 0; i < RN[n]; i++) {
                r = RG[n * 8 + i]; m = r >> 21; e = r & 0x3FF; f = m & 2 ? (r >> 15) & 15 : 0; l = m & 4 ? (r >> 11) & 15 : 0;
                if (f == 0 && a == 2 && e == 0x200) f = cuando(b, l ? l : 16, 0);
                if (f == 0 && a > 3) for (f = 0; f < NCX; f++) if ((CX[f] >> 11) == b && (CR[f] >> (a == 4 ? 19 : 21) & 1)) { f = (CX[f] >> 5) & 15; break; }
                if (f > 15) f = 0;
                if (f == 0) continue;
                if (a == 3 && e == 0x200) continue;
                if (a == 2 && (e != 0x200 && e != 0x100 || ley(b, 3, f << 5 | l << 1) == 0x100)) continue;
                if (a == 2 && ley(b, 3, f << 5 | l << 1) > 0x200) continue;
                if (a == 1 && e != 0x3FF && e != 0x102) continue;
                if (k) { k--; continue; }
                if (a == 1 && e == 0x102) { TX("saltar "); cosa(f); } else hacer(b, f, m & 4 ? l : 0);
                TX(" = "); 
                if (l) { TX("conseguir "); cosa(l); TX(", "); }
                TX("ir a "); cosa(f); TX(", boton "); pn(b);
                return 1;
            }
        }
    }
    return 0;
}
void dibuja() {
    W x, y, c, n, v, i;
    FIL = 0; LX = 0; sal(12);
    COL = 15; TX("  UN ROBOT QUE VIVE SOLO"); COL = 7; if (!AFU) { TX("   mundo "); pn(MUN); } TX("   casa "); pn(S[7]); TX("   botones apretados: "); pn(NAC); baja();
    for (y = 0; y < 11; y++) {
        for (x = 0; x < 16; x++) {
            c = y * 16 + x; n = MA[c]; v = n ? n - 1 : 0;
            if (c == S[1] * 16 + S[0]) { COL = 10; pc(S[2] == 0 ? 0x25B2 : S[2] == 1 ? 0x25BA : S[2] == 2 ? 0x25BC : 0x25C4); pc(32); continue; }
            if (AFU) { if (n == 0) { COL = 7; pc(32); pc(32); continue; } COL = n == 1 ? 8 : 11; pc(n == 1 ? 0xB7 : n == 17 ? '?' : 96 + v); pc(32); continue; }
            v = WM[c]; COL = n ? SCO[v] : 8; pc(SIM[v]); if (v == 1) pc(SIM[1]); else pc(32);    /* (lo que todavia no vio va en gris) */
        }
        hasta_col(36);
        if (y == 0) { TX("bateria "); n = S[5] / 7; COL = S[5] < 25 ? 9 : 11; for (i = 0; i < 14; i++) pc(i < n || i == 0 && S[5] ? 0x2588 : 0x2591); COL = 7; pc(32); pn(S[5]); }
        if (y == 1) { TX("lleva   "); cosa(S[6]); }
        if (y == 3) { COL = 15; TX("quiere "); meta(); }
        if (y > 3 && y < 8 && QN > y - 3) { TX("  para eso: "); i = y - 3; if (QV[i] == 0 && QW[i] < 16 && QW[i]) { TX("soltar "); cosa(QW[i]); } else hacer(QB[i], QV[i], QW[i]); }
        if (y == 8) { TX("lo que espera le sale "); n = NTO ? NBI * 100 / NTO : 0; pn(n > 100 ? 100 : n); TX(" de cada 100 veces"); }
        if (y == 9) { TX("se quedo sin bateria: "); pn(NMU); }
        if (y == 10 && !AFU && NPH > 1) { TX("botones por casa:"); i = NPH > 7 ? NPH - 6 : 1; while (i < NPH) { pc(32); pn(PH[i % 6]); i++; } }
        baja();
    }
    COL = 14;
    if (NOV) {
        pc(32); pc(32); pn(NOVT); TX(": ");
        if (NOV == 1) { TX("el boton "); pn(NOVB); TX(" ya no hace lo de antes: se dio cuenta, y lo aprende de nuevo"); }
        else if (NOV == 2) TX("se quedo sin bateria: alguien lo cargo y le acomodo la casa");
        else if (NOV == 3) { TX("le salio algo nuevo: "); hacer(NOVB, NOVV, NOVW); }
        else if (NOV == 4) TX("paso a otra casa");
        else if (NOV == 5) TX("(le cambiaste dos botones, y no lo sabe)");
        else if (NOV == 6) TX("(le moviste el cargador, y no lo sabe)");
        else TX("(le pusiste una pared)");
    }
    baja();
    COL = 15; TX("Lo que sabe de sus botones"); hasta_col(36); COL = 15; TX("Lo que sabe hacer"); baja();
    for (y = 0; y < 9; y++) { if (y < NB) boton(y + 1); hasta_col(36); habilidad(y); baja(); }
    COL = 8;
    if (AFU) TX("Enter: terminar"); else TX("Enter: terminar | para molestarlo: b botones  c cargador  p pared  n casa | + -");
    baja();
}
/* ===== la union con el kernel ===== */
#ifndef NATIVO
W MARCA, SUMA;             /* para saber si lo que hay en el disco es de una vida, y esta entero */
W num_de(W k) {            /* el numero k de la linea que escribieron ; 99999: no hay */
    W i = 0, n = MEM[K_TK_LEN], v, c;
    while (i < n) {
        c = MEM[K_TKB + i];
        if (c < '0' || c > '9') { i++; continue; }
        v = 0;
        while (i < n) { c = MEM[K_TKB + i]; if (c < '0' || c > '9') break; v = v * 10 + c - '0'; i++; }
        if (k == 0) return v;
        k--;
    }
    return 99999;
}
W ocho() {                 /* los ocho numeros que manda el cuerpo de verdad ; 0: no los mando */
    W i;
    if (linea() > 60) return 0;
    for (i = 0; i < 8; i++) if (num_de(i) == 99999) return 0;
    for (i = 0; i < 8; i++) S[i] = num_de(i);
    S[0] = S[0] & 15; S[1] = S[1] & 15; S[2] = S[2] & 3; S[4] = S[4] & 15; S[6] = S[6] & 15;
    if (S[3] == 0 || S[3] > 15) S[3] = 15;
    return 1;
}
W afuera(W b) { DI("> "); dn(b); DI(" : "); return ocho(); }
W cuenta() { W i, s = 7; SUMA = 0; for (i = K_VID_D0; i < K_VID_DG; i++) s = s * 31 + MEM[i]; return s; }
void guarda() { MARCA = 0x56494431; SUMA = cuenta(); disco(2); }
W recuerda() { W s; disco(1); s = SUMA; if (MARCA != 0x56494431) return 0; if (cuenta() != s) return 0; SUMA = s; return 1; }
#endif
/* ===== la vida ===== */
void vida(W max) {
    W b, i, t;
    while (1) {
        reloj();
        b = decide();
        if (!max && !AFU) { dibuja(); espera(VEL); }
        for (i = 0; i < 8; i++) A0[i] = S[i];
        NAC++;
        if (AFU) { if (!afuera(b)) return; } else w_hace(b);
        siguio(entiende(b));
        if (S[7] != A0[7]) guarda();
        if (AFU) continue;
        t = tecla();
        if (t == 10 || t == 'q') return;
        if (t == '+') VEL = VEL / 2;
        if (t == '-') VEL = VEL < 1000 ? VEL * 2 + 10 : VEL;
        if (t) w_molesta(t);
        if (t == 'b') nota(5, 0, 0, 0); else if (t == 'c') nota(6, 0, 0, 0); else if (t == 'p') nota(7, 0, 0, 0);
        if (max && NAC >= max) return;
    }
}
#ifndef NATIVO
void vida_empieza() {
    W n, max, i;
    borra(K_VID_DF);
    DI("Soy un robot que vive solo: no se que hace cada uno de mis botones, ni que es cada cosa, ni que hay que hacer.\nMundo (un numero = uno inventado, con casas ; Enter = un cuerpo de verdad: me decis vos lo que siento): ");
    if (linea() > 60) return;
    n = num_de(0); max = num_de(1); if (max == 99999) max = 0;
    if (n != 99999) {
        if (recuerda() && MUN == n && !AFU) DI("(sigo donde quede)\n");
        else { borra(K_VID_DG); MUN = n; VEL = 120; AZ = 12345 + n; mente_ini(); w_nace(n); w_siente(); mira(); }
    } else {
        AFU = 1; AZ = 12345; mente_ini();
        DI("Cuantos botones tengo? (1 a 8): ");
        if (linea() > 60) return;
        NB = num_de(0); if (NB < 1 || NB > 8) return;
        DI("En cada vuelta digo que boton aprieto, y me contestas ocho numeros: x y rumbo(0 norte, 1 este, 2 sur, 3 oeste) distancia cosa bateria lleva casa ; Enter = terminar\nAhora: ");
        if (!ocho()) return;
        mira();
    }
    simbolos();
    if (!max && !AFU) for (i = 0; i < 24; i++) sal(10);
    vida(max);
    if (!AFU) guarda();
    for (i = 0; i < 24; i++) HL[i] = 0;
    if (max || AFU) sal(10);
    dibuja();
    sal(10);
}
#endif
