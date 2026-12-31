#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ENSAMBLADOR  (herramienta de construcción; NO participa cuando el sistema corre)
Convierte kernel.asm en una imagen de disco (palabras de 32 bits, little-endian).

Uso:  python3 ensamblador.py kernel.asm disco.img [-D NOMBRE=VALOR ...] [--mapa]

Formato de instrucción (32 bits):   [op:8][rd:4][rs:4][imm:16]
Registros: r0 (siempre 0) .. r15   alias: lr=r14  sp=r15
Directivas: .equ N, expr | .org expr | .word e,e,.. | .str "texto" | .if expr / .ifnot expr / .else / .endif (ensamblado condicional)
            .salidas_cortas (desde ahí,  [LI r1, 0|1] ; POP lr ; RET  seguidos y sin etiqueta en el medio son un salto a
                sal_x, sal_0 o sal_1, que están escritos antes en el programa: 1 palabra en vez de 3 a 4)
            .empaquetar (desde ahí, cada .str guarda 4 letras por palabra, la primera en los bits bajos; letras <= 255)
            .org expr, lugar (lo que sigue corre en expr, pero en la imagen, y en el disco, va en lugar: lo trae el programa) [tk67]
            .seccion NOMBRE [, expr, lugar] ... .fin_seccion (lo de adentro va a otro pedazo, que sigue donde quedó: la primera vez dice dónde corre
             y dónde va en el disco. Así lo que se trae del disco puede quedar escrito en su lugar de siempre) [tk72]
            .tope expr (lo escrito desde el último .org no puede pasar de esa dirección: si pasa, no ensambla) [tk66]
Pseudo-instrucciones: PUSH rd, POP rd, NOP, LIW rd, expr32
"""
import re
import struct
import sys

OPS = ["HALT", "LI", "LUI", "MOV", "ADD", "SUB", "MUL", "AND", "OR", "XOR", "SHL", "SHR",
       "MOD", "SLT", "SEQ", "DIV", "ADDI", "MULI", "ANDI", "ORI", "XORI", "SHLI", "SHRI",
       "MODI", "SLTI", "SEQI", "DIVI", "LD", "ST", "JMP", "JZ", "JNZ", "CALL", "CALLR",
       "RET", "JR"]
OPN = {n: i for i, n in enumerate(OPS)}
FORMA = {}
for n in ("LI", "LUI", "ADDI", "MULI", "ANDI", "ORI", "XORI", "SHLI", "SHRI", "MODI",
          "SLTI", "SEQI", "DIVI"):
    FORMA[n] = "ri"
for n in ("MOV", "ADD", "SUB", "MUL", "AND", "OR", "XOR", "SHL", "SHR", "MOD", "SLT",
          "SEQ", "DIV"):
    FORMA[n] = "rr"
FORMA.update({"LD": "rri", "ST": "rri", "JMP": "L", "JZ": "rL", "JNZ": "rL",
              "CALL": "A", "CALLR": "R", "JR": "R", "HALT": "-", "RET": "-"})
PSEUDO_TAM = {"PUSH": 2, "POP": 2, "NOP": 1, "LIW": 2}
SECTOR = 256


class Error(Exception):
    pass


def limpiar(linea):
    out, en_cad = [], False
    for ch in linea:
        if ch == '"':
            en_cad = not en_cad
        if ch == ";" and not en_cad:
            break
        out.append(ch)
    return "".join(out).strip()


def reg(tok):
    t = tok.strip().lower()
    t = {"lr": "r14", "sp": "r15"}.get(t, t)
    m = re.fullmatch(r"r(\d+)", t)
    if not m or int(m.group(1)) > 15:
        raise Error(f"registro inválido: {tok}")
    return int(m.group(1))


class Imagen(dict):
    def __setitem__(self, k, v):            # dos cosas en la misma palabra (p. ej. un .org que se queda corto)
        if k in self:
            raise Error(f"la palabra {k} ya estaba ocupada")
        super().__setitem__(k, v)


class Ensamblador:
    def __init__(self, defs=None):
        self.etq, self.equs, self.defs = {}, {}, defs or {}
        self.items = []
        self.corr = []                  # tk67: (desde que renglon, cuanto se corre en la imagen)
        self.secs, self.disp, self.fuera = {}, 0, None     # tk72: secciones: donde quedo cada una ; cuanto se corre lo de ahora ; a donde se vuelve
        self.empaquetar = False
        self.cortas = False
        self.con_etq = set()            # lugares (de la imagen) con etiqueta

    # ---------- expresiones
    def valor(self, tok, pila=()):
        if re.match(r"^(0[xX][0-9a-fA-F]+|\d+)$", tok):
            return int(tok, 0)
        if tok in self.defs:
            return self.defs[tok]
        if tok in self.etq:
            return self.etq[tok]
        if tok in self.equs:
            if tok in pila:
                raise Error(f"definición circular: {tok}")
            return self.ev(self.equs[tok], pila + (tok,))
        if tok.startswith("OP_") and tok[3:] in OPN:
            return OPN[tok[3:]]
        if tok == "NOPS":
            return len(OPS)
        raise Error(f"símbolo desconocido: {tok}")

    def ev(self, expr, pila=()):
        expr = expr.replace(" ", "")
        total, signo = 0, 1
        for t in re.findall(r"[+-]|[^+-]+", expr):
            if t == "+":
                continue
            if t == "-":
                signo = -signo
                continue
            total += signo * self.valor(t, pila)
            signo = 1
        return total

    # ---------- pasada 1: direcciones
    def pasada1(self, texto):
        pc = 0
        cond = []                       # pila de ensamblado condicional: (activo antes, esta rama activa)
        for n, linea in enumerate(texto.splitlines(), 1):
            l = limpiar(linea)
            if not l:
                continue
            if re.match(r"^\.(if|ifnot|else|endif)\b", l):
                d, _, resto = l.partition(" ")
                try:
                    if d in (".if", ".ifnot"):
                        previo = all(a for _, a in cond)
                        v = (self.ev(resto.strip()) != 0) if previo else False
                        cond.append((previo, v if d == ".if" else (not v) and previo))
                    elif d == ".else":
                        if not cond:
                            raise Error(".else sin .if")
                        previo, act = cond.pop()
                        cond.append((previo, previo and not act))
                    else:
                        if not cond:
                            raise Error(".endif sin .if")
                        cond.pop()
                except Error as e:
                    raise Error(f"línea {n}: {e}")
                continue
            if not all(a for _, a in cond):
                continue
            m = re.match(r"^([A-Za-z_]\w*):\s*(.*)$", l)
            if m:
                if m.group(1) in self.etq:
                    raise Error(f"etiqueta repetida: {m.group(1)}")
                self.etq[m.group(1)] = pc
                self.con_etq.add(pc + self.disp)
                l = m.group(2)
                if not l:
                    continue
            try:
                if l.startswith("."):
                    d, _, resto = l.partition(" ")
                    resto = resto.strip()
                    if d == ".equ":
                        nom, _, e = resto.partition(",")
                        self.equs[nom.strip()] = e.strip()
                    elif d == ".org":
                        e, _, lug = resto.partition(",")
                        pc = self.ev(e)
                        self.disp = self.ev(lug) - pc if lug.strip() else 0
                        self.corr.append((len(self.items), self.disp))
                    elif d == ".seccion":
                        nom, *q = [x.strip() for x in resto.split(",")]
                        if self.fuera:
                            raise Error("una sección adentro de otra")
                        if q:
                            self.secs[nom] = (self.ev(q[0]), self.ev(q[1]) - self.ev(q[0]))
                        if nom not in self.secs:
                            raise Error(f"la sección {nom} no dice dónde va")
                        self.fuera = (nom, pc, self.disp)
                        pc, self.disp = self.secs[nom]
                        self.corr.append((len(self.items), self.disp))
                    elif d == ".fin_seccion":
                        if not self.fuera:
                            raise Error(".fin_seccion sin .seccion")
                        nom, q, disp = self.fuera
                        self.secs[nom] = (pc, self.disp)
                        self.fuera, pc, self.disp = None, q, disp
                        self.corr.append((len(self.items), self.disp))
                    elif d == ".word":
                        k = len([x for x in resto.split(",") if x.strip()])
                        self.items.append((n, pc, ".word", resto))
                        pc += k
                    elif d == ".str":
                        s = self.cadena(resto)
                        if self.empaquetar:
                            if any(ord(ch) > 255 for ch in s):
                                raise Error("cadena empaquetada con una letra > 255")
                            self.items.append((n, pc, ".strp", s))
                            pc += (len(s) + 4) // 4      # letras + el 0 final, de a 4 por palabra
                        else:
                            self.items.append((n, pc, ".str", s))
                            pc += len(s) + 1
                    elif d == ".empaquetar":
                        self.empaquetar = True
                    elif d == ".tope":
                        if pc > self.ev(resto):
                            raise Error(f"el bloque pasa de {resto} por {pc - self.ev(resto)} palabras")
                    elif d == ".salidas_cortas":
                        self.cortas = True
                    else:
                        raise Error(f"directiva desconocida {d}")
                else:
                    op, _, resto = l.partition(" ")
                    op = op.upper()
                    if op == "RET" and self.cortas and pc + self.disp not in self.con_etq and self.items[-1][1:] == (pc - 2, "POP", "lr"):
                        self.items.pop()
                        pc -= 2
                        op, resto = "JMP", "sal_x"
                        a = self.items[-1]
                        if pc + self.disp not in self.con_etq and a[1:3] == (pc - 1, "LI") and a[3].replace(" ", "") in ("r1,0", "r1,1"):
                            self.items.pop()
                            pc -= 1
                            resto = "sal_" + a[3][-1]
                    self.items.append((n, pc, op, resto.strip()))
                    pc += PSEUDO_TAM.get(op, 1)
            except Error as e:
                raise Error(f"línea {n}: {e}")
        if cond:
            raise Error(".if sin .endif")
        if self.fuera:
            raise Error(".seccion sin .fin_seccion")

    @staticmethod
    def cadena(resto):
        m = re.fullmatch(r'"(.*)"', resto)
        if not m:
            raise Error("cadena mal formada")
        return m.group(1).replace("\\n", "\n")

    # ---------- pasada 2: código
    def codificar(self, op, rd, rs, imm):
        if not -32768 <= imm <= 65535:
            raise Error(f"inmediato fuera de rango: {imm}")
        return (OPN[op] << 24) | (rd << 20) | (rs << 16) | (imm & 0xFFFF)

    def pasada2(self):
        img = Imagen()
        corr, d = list(self.corr), 0
        for k, (n, pc, op, resto) in enumerate(self.items):
            while corr and corr[0][0] <= k:
                d = corr.pop(0)[1]              # tk67: cuanto se corre en la imagen
            try:
                if op == ".word":
                    for i, e in enumerate(x for x in resto.split(",") if x.strip()):
                        img[pc + d + i] = self.ev(e) & 0xFFFFFFFF
                elif op == ".str":
                    for i, ch in enumerate(resto):
                        img[pc + d + i] = ord(ch)
                    img[pc + d + len(resto)] = 0
                elif op == ".strp":
                    b = [ord(ch) for ch in resto] + [0]
                    b += [0] * (-len(b) % 4)
                    for i in range(0, len(b), 4):
                        img[pc + d + i // 4] = b[i] | (b[i+1] << 8) | (b[i+2] << 16) | (b[i+3] << 24)
                else:
                    for i, w in enumerate(self.instruccion(op, resto, pc)):
                        img[pc + d + i] = w
            except Error as e:
                raise Error(f"línea {n}: {e}")
        return img

    def instruccion(self, op, resto, pc):
        args = [a.strip() for a in resto.split(",")] if resto else []
        if op == "NOP":
            return [self.codificar("MOV", 0, 0, 0)]
        if op == "PUSH":
            return [self.codificar("ADDI", 15, 0, -1), self.codificar("ST", reg(args[0]), 15, 0)]
        if op == "POP":
            return [self.codificar("LD", reg(args[0]), 15, 0), self.codificar("ADDI", 15, 0, 1)]
        if op == "LIW":
            v = self.ev(args[1]) & 0xFFFFFFFF
            rd = reg(args[0])
            return [self.codificar("LUI", rd, 0, v >> 16), self.codificar("ORI", rd, 0, v & 0xFFFF)]
        if op not in FORMA:
            raise Error(f"instrucción desconocida: {op}")
        f = FORMA[op]
        if f == "-":
            return [self.codificar(op, 0, 0, 0)]
        if f == "ri":
            return [self.codificar(op, reg(args[0]), 0, self.ev(args[1]))]
        if f == "rr":
            return [self.codificar(op, reg(args[0]), reg(args[1]), 0)]
        if f == "rri":
            return [self.codificar(op, reg(args[0]), reg(args[1]), self.ev(args[2]))]
        if f == "L":
            return [self.codificar(op, 0, 0, lejos(self.ev(args[0]) - (pc + 1)))]
        if f == "rL":
            return [self.codificar(op, reg(args[0]), 0, lejos(self.ev(args[1]) - (pc + 1)))]
        if f == "A":
            return [self.codificar(op, 0, 0, self.ev(args[0]))]
        if f == "R":
            return [self.codificar(op, 0, reg(args[0]), 0)]


def lejos(d):                                   # tk67: un salto a mas de 32767 da la vuelta: la maquina cuenta las direcciones modulo 65536
    return (d + 0x8000) % 0x10000 - 0x8000


def main():
    a = sys.argv[1:]
    if len(a) < 2:
        sys.exit(__doc__)
    defs, mapa, pos = {}, False, []
    i = 0
    while i < len(a):
        if a[i] == "-D":
            k, _, v = a[i + 1].partition("=")
            defs[k] = int(v, 0)
            i += 2
        elif a[i] == "--mapa":
            mapa = True
            i += 1
        else:
            pos.append(a[i])
            i += 1
    asm = Ensamblador(defs)
    texto = open(pos[0], encoding="utf-8").read()
    try:
        asm.pasada1(texto)
        img = asm.pasada2()
    except Error as e:
        sys.exit(f"ERROR: {e}")
    n = max(img) + 1
    n = (n + SECTOR - 1) // SECTOR * SECTOR
    palabras = [img.get(i, 0) for i in range(n)]
    with open(pos[1], "wb") as f:
        f.write(struct.pack(f"<{n}I", *palabras))
    try:                                        # tk63: segundo bloque de programa (sectores B2_SEC a B2_FIN - 1), si lo hay
        b2, b2f = asm.valor("B2_SEC") * SECTOR, asm.valor("B2_FIN") * SECTOR
    except Error:
        b2 = b2f = max(img) + 1
    try:
        limite = asm.valor("VARS")
    except Error:
        limite = b2
    if limite in img and limite - 1 in img:     # el primer bloque sigue de largo
        limite = b2
    uno = max(x for x in img if x < min(limite, b2)) + 1
    medio = [x for x in img if limite <= x < b2]      # tk66: codigo en lugares libres de la zona de datos
    seg = [x for x in img if b2 <= x < b2f]
    resto = [x for x in img if x >= b2f]              # tk72: secciones despues de lo que se guarda
    dos = (f" + {len(medio)} en la zona de datos" if medio else "") + (f" + {max(seg) + 1 - b2} en el segundo bloque" if seg else "") + (f" + {len(resto)} en secciones aparte" if resto else "")
    print(f"imagen: {pos[1]}  ({uno} palabras usadas{dos}, {n // SECTOR} sectores)")
    try:
        limite = asm.valor("VARS")
        if uno > limite:
            print(f"AVISO: el kernel ({uno} palabras) invade la zona de datos (desde {limite})")
    except Error:
        pass
    if [x for x in resto if x < 204 * SECTOR]:
        print(f"AVISO: hay programa donde va lo que se guarda (desde el sector {b2f // SECTOR})")
    if mapa:
        for k, v in sorted(asm.etq.items(), key=lambda x: x[1]):
            print(f"  {v:5d}  {k}")


if __name__ == "__main__":
    main()
