#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
COMPILADOR  (herramienta de construccion; NO participa cuando el sistema corre)
Traduce un C chico (vida.c) al ensamblador de la maquina.  El mismo archivo se puede compilar con gcc, y asi se comprueba que la traduccion hace lo mismo.

Uso:  python3 compilador.py vida.c vida.asm BASE_DE_DATOS [BASE_L]     (BASE_DE_DATOS: desde donde van las variables ; BASE_L: las de tipo L)
      deja vida.asm (las variables, y la parte VID del programa) y vida_2.asm (la parte VI2: esta en otro lugar de la memoria)

Que entiende: todo son palabras sin signo de 32 bits.  W: variable que se guarda en el disco ; N: lo mismo, pero va despues de las W
(lo nuevo: asi sirve lo que guardo una version anterior) ; T: variable que no se guarda ; L: lo mismo, pero lejos (BASE_L) ; void.  Listas de tamano fijo, globales.
Funciones sin recursion (sus variables tienen lugar fijo), if, else, while, for, break, continue, return, y las cuentas de C.
De afuera: MEM[] (toda la memoria), sal(c) escribe un caracter, tecla(), espera(ms), reloj(), TX("texto") (a la linea que se arma), DI("texto") (derecho),
K_NOMBRE: un nombre del kernel ; #pragma parte VID o VI2: donde va el programa que sigue ; #pragma textos VI2: donde van los textos ; #pragma encima A B = C D: las listas C y D van en el lugar de A y B, que tienen que estar seguidas (controla que entren, y que ninguna funcion que use unas llame a otra que use las otras) ; y las EXTERNAS (del kernel; reciben en r1).
"""
import re, sys
EXTERNAS = {"disco": "ve_disco", "linea": "tk_linea", "dn": "putn", "borra": "ve_borra"}
TOK = re.compile(r'\s+|//[^\n]*|/\*.*?\*/|("(?:[^"\\]|\\.)*")|(\'(?:[^\'\\]|\\.)\')|(0[xX][0-9a-fA-F]+|\d+)|([A-Za-z_]\w*)|(<<=|>>=|\+\+|--|<<|>>|<=|>=|==|!=|&&|\|\||[-+*/%&|^]=|[-+*/%&|^~!<>=?:;,(){}\[\]])', re.S)
PREC = {"*": 10, "/": 10, "%": 10, "+": 9, "-": 9, "<<": 8, ">>": 8, "<": 7, ">": 7, "<=": 7, ">=": 7, "==": 6, "!=": 6, "&": 5, "^": 4, "|": 3, "&&": 2, "||": 1}
MASC = 0xFFFFFFFF
NMAX = 9                                   # r1 a r9 para las cuentas

class Comp:
    def __init__(s, txt):
        s.defs = {}; out = []; salta = [False]; s.partes = [(0, "VID")]; s.textos = "VID"; s.encima = []; s.usan = {}; s.llaman = {}
        for nl, l in enumerate(txt.split("\n"), 1):
            m = re.match(r"\s*#\s*(\w+)\s*(.*)", l)
            if not m: out.append("" if salta[-1] else l); continue
            d, r = m[1], re.sub(r"/\*.*?\*/", "", m[2]).split(); out.append("")
            if d == "ifndef": salta.append(salta[-1] or r[0] in s.defs)
            elif d == "ifdef": salta.append(salta[-1] or r[0] not in s.defs)
            elif d == "else": salta[-1] = not salta[-1]
            elif d == "endif": salta.pop()
            elif d == "define" and not salta[-1]: s.defs[r[0]] = " ".join(r[1:])
            elif d == "pragma" and not salta[-1]:
                if r[0] == "parte": s.partes.append((nl, r[1]))
                elif r[0] == "textos": s.textos = r[1]
                elif r[0] == "encima": k = r.index("="); s.encima.append((r[1:k], r[k + 1:]))
        s.lin = out; txt = "\n".join(out); s.t = []; i = 0; ln = 1
        while i < len(txt):
            m = TOK.match(txt, i)
            if not m: raise SyntaxError(f"linea {ln}: {txt[i:i+20]!r}")
            for k, z in ((1, "s"), (2, "n"), (3, "n"), (4, "v"), (5, "o")):
                if m[k] is not None:
                    v = m[k]
                    if k == 2: v = ord(eval(v))
                    elif k == 3: v = int(v, 0)
                    elif k == 1: v = eval(v)
                    elif k == 4 and v in s.defs: v = int(s.defs[v], 0); z = "n"
                    s.t.append((z, v, ln))
            ln += m[0].count("\n"); i = m.end()
        s.t.append(("f", "", ln)); s.p = 0; s.glob = {}; s.fun = {}; s.guar = []; s.nuev = []; s.temp = []; s.lejo = []; s.cod = []; s.txt = {}; s.n = 0; s.f = None; s.loc = {}; s.ult = 0; s.reg = {}
    # --- lectura
    def mira(s, *v): return s.t[s.p][0] == "o" and s.t[s.p][1] in v
    def come(s, v=None):
        t = s.t[s.p]
        if v is not None and t[1] != v: raise SyntaxError(f"linea {t[2]}: esperaba {v!r} y hay {t[1]!r}")
        s.p += 1; return t[1]
    def si(s, v):
        if s.mira(v): s.p += 1; return True
        return False
    def prim(s):
        k, v, ln = s.t[s.p]
        if s.si("("): e = s.expr(); s.come(")"); return e
        for o in ("-", "~", "!"):
            if s.si(o):
                e = s.prim()
                if e[0] == "n": return ("n", {"-": -e[1], "~": ~e[1], "!": int(not e[1])}[o] & MASC)
                return ("u", o, e)
        s.p += 1
        if k == "n": return ("n", v & MASC)
        if k == "s": return ("s", v)
        if k == "v" and v[:2] == "K_": return ("k", v[2:])
        if k != "v": raise SyntaxError(f"linea {ln}: {v!r}")
        if s.si("("):
            a = []
            while not s.mira(")"):
                a.append(s.expr())
                if not s.si(","): break
            s.come(")"); s.llaman.setdefault(s.f, set()).add(v); return ("c", v, a)
        if s.si("["): e = s.expr(); s.come("]"); return ("i", s.dire(v, ln), e)
        return ("v", s.dire(v, ln))
    def dire(s, v, ln):
        if v in s.loc: return s.loc[v]
        if v in s.glob or v == "MEM": s.usan.setdefault(s.f, set()).add(v); return v
        raise SyntaxError(f"linea {ln}: no conozco {v}")
    def expr(s, mn=1):
        a = s.prim()
        while s.t[s.p][0] == "o" and s.t[s.p][1] in PREC and PREC[s.t[s.p][1]] >= mn:
            o = s.come(); b = s.expr(PREC[o] + 1)
            if a[0] == "n" and b[0] == "n":
                x, y = a[1], b[1]
                a = ("n", {"*": lambda: x * y, "/": lambda: x // y, "%": lambda: x % y, "+": lambda: x + y, "-": lambda: x - y, "<<": lambda: x << y, ">>": lambda: x >> y, "<": lambda: int(x < y), ">": lambda: int(x > y),
                           "<=": lambda: int(x <= y), ">=": lambda: int(x >= y), "==": lambda: int(x == y), "!=": lambda: int(x != y), "&": lambda: x & y, "^": lambda: x ^ y, "|": lambda: x | y, "&&": lambda: int(bool(x and y)), "||": lambda: int(bool(x or y))}[o]() & MASC)
            else:
                if a[0] == "n" and o in ("+", "*", "&", "|", "^"): a, b = b, a
                a = ("b", o, a, b)
        if mn == 1 and s.si("?"): b = s.expr(); s.come(":"); c = s.expr(); a = ("?", a, b, c)
        return a
    # --- escritura
    def e(s, x):
        s.cod.append("    " + x)
    def et(s, l): s.cod.append(l + ":"); s.reg = {}
    def nueva(s): s.n += 1; return f"vidz{s.n}"
    def llama(s, e): return e[0] == "c" or any(s.llama(x) for x in e[1:] if isinstance(x, tuple)) or (e[0] == "c")
    def carga(s, t, n):                       # r[t] = variable n
        if s.reg.get(t) == n: return
        s.e(f"LD r{t}, r0, {s.nom(n)}"); s.reg[t] = n
    def usa(s, t): s.reg.pop(t, None)
    def nom(s, n): return "VV_" + n
    def num(s, t, v):
        s.usa(t); v &= MASC
        s.e(f"LI r{t}, {v}" if v < 65536 else f"LIW r{t}, {v}")
    def indice(s, arr, ix, t):                # deja en r[t] lo que hay que sumar ; -> texto de la base
        base = "0" if arr == "MEM" else s.nom(arr)
        if ix[0] == "n": return "r0", (f"{base}+{ix[1]}" if ix[1] else base)
        if ix[0] == "b" and ix[1] == "+" and ix[3][0] == "n" and ix[3][1] < 32768: s.ev(ix[2], t); return f"r{t}", f"{base}+{ix[3][1]}"
        if ix[0] == "b" and ix[1] == "-" and ix[3][0] == "n" and ix[3][1] < 32768: s.ev(ix[2], t); return f"r{t}", f"{base}-{ix[3][1]}"
        s.ev(ix, t); return f"r{t}", base
    def dos(s, a, b, t):                      # a en r[t], b en r[t+1]
        if t >= NMAX: raise SyntaxError("cuenta demasiado larga")
        if s.llama(b):
            s.ev(a, t); s.e(f"PUSH r{t}"); s.ev(b, t); s.e(f"MOV r{t+1}, r{t}"); s.usa(t + 1); s.e(f"POP r{t}"); s.usa(t)
        else: s.ev(a, t); s.ev(b, t + 1)
    def cmp(s, e, t):                         # deja 0/1 en r[t] ; -> si esta al reves
        o, a, b = e[1], e[2], e[3]
        if b[0] == "n" and b[1] < 65535:
            k = b[1]; s.ev(a, t); s.usa(t)
            if o in ("==", "!="): s.e(f"SEQI r{t}, {k}"); return o == "!="
            if o in ("<", ">="): s.e(f"SLTI r{t}, {k}"); return o == ">="
            s.e(f"SLTI r{t}, {k+1}"); return o == ">"
        if o in (">", "<="): s.dos(b, a, t); s.usa(t); s.e(f"SLT r{t}, r{t+1}"); return o == "<="
        s.dos(a, b, t); s.usa(t); s.e(("SEQ" if o in ("==", "!=") else "SLT") + f" r{t}, r{t+1}"); return o in ("!=", ">=")
    def ev(s, e, t):
        k = e[0]
        if k == "n": s.num(t, e[1])
        elif k == "v": s.carga(t, e[1])
        elif k == "k": s.usa(t); s.e(f"LI r{t}, {e[1]}")
        elif k == "i": r, b = s.indice(e[1], e[2], t); s.usa(t); s.e(f"LD r{t}, {r}, {b}")
        elif k == "u":
            s.ev(e[2], t); s.usa(t)
            if e[1] == "!": s.e(f"SEQI r{t}, 0")
            elif e[1] == "~": s.e(f"LIW r{t+1}, 0xFFFFFFFF"); s.usa(t + 1); s.e(f"XOR r{t}, r{t+1}")
            else: s.e(f"MOV r{t+1}, r{t}"); s.usa(t + 1); s.e(f"LI r{t}, 0"); s.e(f"SUB r{t}, r{t+1}")
        elif k == "c": s.pide(e); (t != 1) and s.e(f"MOV r{t}, r1"); s.usa(t)
        elif k == "?" or (k == "b" and e[1] in ("&&", "||")):
            l, f = s.nueva(), s.nueva(); c, x, y = (e[1], e[2], e[3]) if k == "?" else (e, ("n", 1), ("n", 0))
            s.salto(c, l, False, t); s.ev(x, t); s.e(f"JMP {f}"); s.et(l); s.ev(y, t); s.et(f)
        elif e[1] in ("<", ">", "<=", ">=", "==", "!="):
            if s.cmp(e, t): s.e(f"XORI r{t}, 1")
        else:
            o, a, b = e[1:]
            if b[0] == "n":
                v = b[1]; n = (-v) & MASC
                if o == "-" and n < 65536 and n < 32768: o, v = "+", n
                if o == "-" and v <= 32768: s.ev(a, t); s.usa(t); s.e(f"ADDI r{t}, -{v}"); return
                if o == "+" and (v < 32768 or v > MASC - 32768): s.ev(a, t); s.usa(t); s.e(f"ADDI r{t}, {v if v < 32768 else v - MASC - 1}"); return
                im = {"*": "MULI", "/": "DIVI", "%": "MODI", "&": "ANDI", "|": "ORI", "^": "XORI", "<<": "SHLI", ">>": "SHRI"}.get(o)
                if im and v < 65536: s.ev(a, t); s.usa(t); s.e(f"{im} r{t}, {v}"); return
            s.dos(a, b, t); s.usa(t)
            s.e({"+": "ADD", "-": "SUB", "*": "MUL", "/": "DIV", "%": "MOD", "&": "AND", "|": "OR", "^": "XOR", "<<": "SHL", ">>": "SHR"}[o] + f" r{t}, r{t+1}")
    def salto(s, e, l, si, t=1):              # salta a l si (e != 0) == si ; r[t] en adelante estan libres
        k = e[0]
        if k == "n":
            if bool(e[1]) == si: s.e(f"JMP {l}")
            return
        if k == "u" and e[1] == "!": return s.salto(e[2], l, not si, t)
        if k == "b" and e[1] in ("&&", "||"):
            if (e[1] == "&&") != si: s.salto(e[2], l, si, t); s.salto(e[3], l, si, t)
            else: x = s.nueva(); s.salto(e[2], x, not si, t); s.salto(e[3], l, si, t); s.et(x)
            return
        if k == "b" and e[1] in ("==", "!=") and e[3] == ("n", 0): s.ev(e[2], t); s.e(("JNZ" if (e[1] == "!=") == si else "JZ") + f" r{t}, {l}"); return
        if k == "b" and e[1] in ("<", ">", "<=", ">=", "==", "!="): inv = s.cmp(e, t); s.e(("JNZ" if si != inv else "JZ") + f" r{t}, {l}"); return
        s.ev(e, t); s.e(("JNZ" if si else "JZ") + f" r{t}, {l}")
    def pide(s, e):
        f, a = e[1], e[2]
        if f == "sal": s.ev(a[0], 1); s.e("ST r1, r0, CON_OUT"); return
        if f == "tecla": s.e("LD r1, r0, KEY"); s.reg = {}; return
        if f == "espera": s.ev(a[0], 1); s.e("ST r1, r0, ESPERA"); return
        if f == "reloj": s.e("ST r0, r0, CLOCK"); return
        if f in ("TX", "DI"):
            x = a[0][1]
            if x not in s.txt: s.txt[x] = f"vidt{len(s.txt)+1}"
            s.e(f"LI r1, {s.txt[x]}")
            if f == "TX": s.e("ST r1, r0, VV_tx_p")
            s.e("CALL vid_tx" if f == "TX" else "CALL puts"); s.reg = {}; return
        if f in EXTERNAS:
            if a: s.ev(a[0], 1)
            s.e(f"CALL {EXTERNAS[f]}"); s.reg = {}; return
        if f not in s.fun: raise SyntaxError(f"no conozco la funcion {f}")
        P = s.fun[f]
        if len(P) != len(a): raise SyntaxError(f"{f}: {len(a)} argumentos")
        if any(s.llama(x) for x in a[1:]):
            for x in a: s.ev(x, 1); s.e("PUSH r1")
            for q in reversed(P): s.e("POP r1"); s.usa(1); s.e(f"ST r1, r0, {s.nom(q)}")
        else:
            for x, q in zip(a, P): s.pon(q, x)
        s.e(f"CALL vid_{f}"); s.reg = {}
    def pon(s, n, e):                         # variable n = e
        if e == ("n", 0): s.e(f"ST r0, r0, {s.nom(n)}")
        else: s.ev(e, 1); s.e(f"ST r1, r0, {s.nom(n)}")
        s.reg = {r: v for r, v in s.reg.items() if v != n}
        if e != ("n", 0): s.reg[1] = n
    OPS = {"+=": "+", "-=": "-", "*=": "*", "/=": "/", "%=": "%", "&=": "&", "|=": "|", "^=": "^", "<<=": "<<", ">>=": ">>"}
    def asigna(s):                            # una asignacion, x++, o una llamada
        e = s.prim(); o = s.t[s.p][1] if s.t[s.p][0] == "o" else None
        if e[0] == "c" and o not in ("=",): s.pide(e); return
        if o in ("++", "--"): s.come(); v = ("b", o[0], e, ("n", 1))
        elif o == "=": s.come(); v = s.expr()
        elif o in s.OPS: s.come(); v = ("b", s.OPS[o], e, s.expr())
        else: raise SyntaxError(f"linea {s.t[s.p][2]}: {o!r}")
        if e[0] == "v": s.pon(e[1], v); return
        if e[0] != "i": raise SyntaxError(f"linea {s.t[s.p][2]}: no se puede asignar")
        if s.llama(e[2]): s.ev(v, 1); s.e("PUSH r1"); r, b = s.indice(e[1], e[2], 2); s.e("POP r1"); s.usa(1)
        else:
            if v == ("n", 0): r, b = s.indice(e[1], e[2], 2); s.e(f"ST r0, {r}, {b}"); return
            s.ev(v, 1); r, b = s.indice(e[1], e[2], 2)
        s.e(f"ST r1, {r}, {b}")
        if e[1] == "MEM": s.reg = {}
    def comenta(s):
        ln = s.t[s.p][2]
        if ln != s.ult and ln <= len(s.lin): s.ult = ln; s.cod.append("; " + s.lin[ln - 1].strip())
    def sent(s, br, co):
        s.comenta(); k, v, ln = s.t[s.p]
        if s.si("{"):
            while not s.si("}"): s.sent(br, co)
            return
        if s.si(";"): return
        if v in ("W", "T", "N", "L") and k == "v":
            s.p += 1
            while True:
                n = s.come(); s.local(n)
                if s.si("="): s.pon(s.loc[n], s.expr())
                if not s.si(","): break
            s.come(";"); return
        if v == "if" and k == "v":
            s.p += 1; s.come("("); c = s.expr(); s.come(")"); l = s.nueva()
            if s.t[s.p][1] in ("break", "continue") and s.t[s.p + 1][1] == ";" and (s.t[s.p][1] == "break" and br or s.t[s.p][1] == "continue" and co):
                d = br if s.t[s.p][1] == "break" else co
                if s.t[s.p + 2][1] != "else": s.p += 2; s.salto(c, d, True); return
            s.salto(c, l, False); s.sent(br, co)
            if s.t[s.p][1] == "else" and s.t[s.p][0] == "v": s.p += 1; f = s.nueva(); s.e(f"JMP {f}"); s.et(l); s.sent(br, co); s.et(f)
            else: s.et(l)
            return
        if v == "while" and k == "v":
            s.p += 1; s.come("("); c = s.expr(); s.come(")"); a, f = s.nueva(), s.nueva(); s.et(a); s.salto(c, f, False); s.sent(f, a); s.e(f"JMP {a}"); s.et(f); return
        if v == "for" and k == "v":
            s.p += 1; s.come("(")
            if not s.mira(";"): s.asigna()
            s.come(";"); c = s.expr() if not s.mira(";") else ("n", 1); s.come(";"); q = s.p; d = 0
            while not (s.mira(")") and d == 0): d += s.mira("("); d -= s.mira(")"); s.p += 1
            fin = s.p; s.p += 1; a, f, g = s.nueva(), s.nueva(), s.nueva(); s.et(a); s.salto(c, f, False); s.sent(f, g); s.et(g); z = s.p; s.p = q
            if q != fin: s.asigna()
            s.p = z; s.e(f"JMP {a}"); s.et(f); return
        if v in ("break", "continue") and k == "v": s.p += 1; s.come(";"); s.e(f"JMP {br if v == 'break' else co}"); return
        if v == "return" and k == "v":
            s.p += 1
            if not s.mira(";"): s.ev(s.expr(), 1)
            s.come(";"); s.e("JMP @F"); return
        s.asigna(); s.come(";")
    def local(s, n): q = f"{s.f}_{n}"; s.loc[n] = q; (q in s.glob) or (s.glob.__setitem__(q, 1), s.temp.append(q))
    def todo(s):
        while s.t[s.p][0] != "f":
            ti = s.come()
            if ti == "extern": s.come(); s.glob.setdefault(s.come(), 1); s.come(";"); continue      # (esta mas abajo)
            n = s.come()
            if s.si("("):
                s.loc = {}; s.f = n; P = []
                while not s.si(")"): s.come("W"); x = s.come(); s.local(x); P.append(s.loc[x]); s.si(",")
                s.fun[n] = P
                if s.si(";"): s.loc = {}; continue                                                    # (solo el encabezado: esta mas abajo)
                ini = len(s.cod); s.cod.append(""); s.p -= 1; s.p += 1; s.cod.append(";@@" + [p for l, p in s.partes if l < s.t[s.p][2]][-1]); s.comenta(); s.cod.append(f"vid_{n}:"); s.reg = {}; s.come("{"); a = len(s.cod)
                while not s.si("}"): s.sent(None, None)
                L = s.cod[a:]; hay = any(x.strip().startswith("CALL") for x in L); fin = s.nueva()
                while L and L[-1].strip() == "JMP @F": L.pop()
                sal = ["    POP lr", "    RET"] if hay else ["    RET"]
                R = ["    PUSH lr"] if hay else []
                for x in L: R += sal if x.strip() == "JMP @F" else [x]
                s.cod[a:] = R + sal; s.loc = {}; continue
            while True:
                k = 1
                if s.si("["): k = s.expr()[1]; s.come("]")
                s.glob[n] = k; (s.guar if ti == "W" else s.nuev if ti == "N" else s.lejo if ti == "L" else s.temp).append(n)
                if not s.si(","): break
                n = s.come()
            s.come(";")
    def texto(s, base, lejos):
        out = ["; ===== traducido de vida.c por compilador.py: no se toca a mano =====", "; --- lo que se guarda en el disco"]; d = base
        for n in s.guar: out.append(f".equ VV_{n}, 0x{d:04X}"); d += s.glob[n]
        nu = d
        for n in s.nuev: out.append(f".equ VV_{n}, 0x{d:04X}"); d += s.glob[n]
        g = d; out.append("; --- lo que no")
        so = [b for a, v in s.encima for b in v]; en = {}
        for n in s.temp:
            if n not in so: en[n] = d; out.append(f".equ VV_{n}, 0x{d:04X}"); d += s.glob[n]
        for a, v in s.encima:
            q = en[a[0]]; fin = en[a[-1]] + s.glob[a[-1]]
            if any(en[x] + s.glob[x] != en[y] for x, y in zip(a, a[1:])): raise SyntaxError(f"encima: {a} no estan seguidas")
            for b in v: out.append(f".equ VV_{b}, 0x{q:04X}"); q += s.glob[b]
            if q > fin: raise SyntaxError(f"encima: {v} ocupan {q - en[a[0]]} palabras, y en {a} hay {fin - en[a[0]]}")
            for x, y in ((set(a), set(v)), (set(v), set(a))):
                for f in s.fun:
                    if not s.usan.get(f, set()) & x: continue
                    va, ya = [f], set()
                    while va:
                        z = va.pop()
                        if z in ya: continue
                        ya.add(z); va += s.llaman.get(z, ())
                        if s.usan.get(z, set()) & y: raise SyntaxError(f"encima: {f} usa {sorted(x)}, y llama a {z}, que usa {sorted(y)}")
        s.le = lejos
        for n in s.lejo: out.append(f".equ VV_{n}, 0x{s.le:04X}"); s.le += s.glob[n]
        out += [f".equ VID_D0, 0x{base:04X}", f".equ VID_DN, 0x{nu:04X}", f".equ VID_DG, 0x{g:04X}", f".equ VID_DF, 0x{d:04X}"]
        C = []                                 # limpieza: saltos a la que sigue, y guardar y volver a leer lo mismo
        for x in s.cod:
            if C and x.endswith(":") and C[-1].strip() == f"JMP {x[:-1]}": C.pop()
            C.append(x)
        P = {"VID": out, "VI2": []}; q = "VID"
        for x in achica(C):
            if x.startswith(";@@"): q = x[3:]
            else: P[q].append(x)
        P[s.textos] += [f'{l}: .str "' + t.replace("\n", "\\n") + '"' for t, l in s.txt.items()]
        return ["\n".join(P[q]) + "\n" for q in ("VID", "VI2")], g - base, d - base

def achica(C):                                 # si una funcion solo llama a otras al final, va de un salto y no guarda lr ; y saca lo que nunca corre
    F = [i for i, x in enumerate(C) if x.startswith(";@@")] + [len(C)]; out = C[:F[0]]      # (cada funcion empieza con la marca de su parte)
    for k in range(len(F) - 1):
        L = C[F[k]:F[k + 1]]; I = [i for i in range(len(L)) if L[i].strip() and not L[i].strip().startswith(";")]
        fin = [(a, b, c) for a, b, c in zip(I, I[1:], I[2:]) if L[a].strip().startswith("CALL ") and L[b].strip() == "POP lr" and L[c].strip() == "RET"]
        if fin and len(fin) == sum(x.strip().startswith("CALL ") for x in L):
            for a, b, c in fin: L[c] = "    JMP " + L[a].split()[1]; L[a] = ""
            L = [x for x in L if x.strip() not in ("PUSH lr", "POP lr")]
        muerto = 0
        for x in L:
            if x.endswith(":"): muerto = 0
            if muerto and x.strip() and not x.strip().startswith(";"): continue
            if x.strip().startswith(("JMP ", "RET")): muerto = 1
            if x.strip() or (out and out[-1].strip()): out.append(x)
    return out

if __name__ == "__main__":
    c = Comp(open(sys.argv[1], encoding="utf-8").read()); c.todo(); t, g, d = c.texto(int(sys.argv[3], 0), int(sys.argv[4], 0) if len(sys.argv) > 4 else 0)
    for f, x in zip((sys.argv[2], sys.argv[2].replace(".asm", "_2.asm")), t):
        open(f, "w", encoding="utf-8").write(x); n = sum(2 if re.match(r"\s+(PUSH|POP|LIW)", y) else 1 for y in x.split("\n") if y.startswith("    "))
        print(f"{f}: unas {n} palabras de programa")
    print(f"se guardan {g}, en total {d} palabras de variables, hasta 0x{int(sys.argv[3], 0) + d:04X} ; las de lejos, hasta 0x{c.le:04X}")
