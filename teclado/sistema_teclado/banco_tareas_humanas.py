#!/usr/bin/env python3
# 25 tareas que le pediria una persona.  Uso, adentro de sistema_teclado/:
#   python3 banco_tareas_humanas.py [semilla]          (la maquina y el disco los arma si faltan, o si son mas viejos que sus fuentes)
# La persona escribe 5 ejemplos, contesta de verdad lo que el sistema le pregunta, y despues lo prueba con entradas NUEVAS: ninguna estuvo entre los ejemplos ni entre las preguntas.
import subprocess, random, re, shutil, os, sys, tempfile
from math import factorial
AQUI = os.path.dirname(os.path.abspath(__file__)); K = os.path.join(AQUI, "maquina_k"); IMG = os.path.join(AQUI, "disco_teclado.img"); MAXIMO = 59999
T = [  # nombre, entradas, funcion, hasta cuanto en los ejemplos, hasta cuanto al probar
    ("suma de dos", 2, lambda a, b: a + b, 20, 40), ("resta a-b (a>=b)", 2, lambda a, b: a - b, 20, 40), ("producto", 2, lambda a, b: a * b, 12, 30),
    ("maximo de 3", 3, lambda a, b, c: max(a, b, c), 30, 60), ("minimo de 2", 2, lambda a, b: min(a, b), 30, 60), ("promedio entero de 2", 2, lambda a, b: (a + b) // 2, 30, 60),
    ("cuadrado", 1, lambda a: a * a, 15, 60), ("cubo", 1, lambda a: a ** 3, 10, 39), ("es par", 1, lambda a: 1 - a % 2, 30, 90), ("resto de dividir por 3", 1, lambda a: a % 3, 30, 90),
    ("a mayor que b", 2, lambda a, b: int(a > b), 20, 40), ("a igual b", 2, lambda a, b: int(a == b), 6, 12), ("distancia |a-b|", 2, lambda a, b: abs(a - b), 20, 40),
    ("2a+3b", 2, lambda a, b: 2 * a + 3 * b, 15, 40), ("(a+b)*c", 3, lambda a, b, c: (a + b) * c, 8, 20), ("a*a+b*b", 2, lambda a, b: a * a + b * b, 10, 30),
    ("triple mas 1", 1, lambda a: 3 * a + 1, 30, 90), ("suma 1..x", 1, lambda a: a * (a + 1) // 2, 9, 15), ("factorial", 1, lambda a: factorial(a), 5, 8),
    ("doble de a+b", 2, lambda a, b: 2 * (a + b), 15, 40), ("a-b o 0", 2, lambda a, b: max(a - b, 0), 20, 40), ("el del medio de 3", 3, lambda a, b, c: sorted((a, b, c))[1], 20, 40),
    ("a/2 entero", 1, lambda a: a // 2, 40, 90), ("a xor b", 2, lambda a, b: a ^ b, 15, 15), ("cuantos de 3 son pares", 3, lambda a, b, c: 3 - (a % 2 + b % 2 + c % 2), 20, 40)]


class Charla:                                   # habla con la maquina como una persona: espera a que pregunte algo, y contesta
    def __init__(s, disco):
        s.p = subprocess.Popen([K, disco], stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0); s.o = ""; s.lee()

    def lee(s):                                 # hasta que quede esperando (toda pregunta termina en ": " o "? ")
        s.o = ""; b = b""
        while True:
            d = os.read(s.p.stdout.fileno(), 65536)
            if not d: break
            b += d
            if b.endswith((b": ", b"? ")): break
        s.o = b.decode("utf-8", "replace")

    def di(s, x): s.p.stdin.write((x + "\n").encode()); s.lee(); return s.o

    def fin(s): s.p.kill(); s.p.wait()


def tarea(t, sem):
    nom, n, f, r1, r2 = t; q = random.Random(f"{sem} {nom}"); vale = lambda x: 0 <= f(*x) <= MAXIMO and not (nom.startswith("resta") and x[0] < x[1]) and not (nom in ("suma 1..x", "factorial") and x[0] < 1)
    todas = lambda r: [x for x in __import__("itertools").product(range(r + 1), repeat=n) if vale(x)]
    while True:                                 # 5 ejemplos ; si la salida es 0 o 1, por lo menos dos de cada una
        E = q.sample(todas(r1), 5); V = [f(*x) for x in E]
        if len(set(V)) >= (3 if len({f(*x) for x in todas(r1)}) > 2 else 2) and (len(set(V)) > 2 or min(V.count(v) for v in set(V)) >= 2): break
    x = os.path.join(tempfile.gettempdir(), f"banco_{os.getpid()}.img"); shutil.copy(IMG, x); d = Charla(x); d.di(str(n))
    for e in E: d.di(" ".join(map(str, e)) + f" {f(*e)}")
    d.di(""); vistas = set(E); preg = 0
    while True:                                 # contesta lo que le pregunte
        m = re.search(r"(?:con|Cuanto da con) ([\d ]+?)(?: me da (\d+)\. Esta bien\?|\?)[^\n]*$", d.o)
        if not m: break
        e = tuple(map(int, m[1].split())); vistas.add(e); preg += 1; d.di("n" if not vale(e) else "" if m[2] and int(m[2]) == f(*e) else str(f(*e)))
    if not re.search(r"Probame[^\n]*: $", d.o): d.fin(); return nom, None, 0, preg
    N = [e for e in todas(r2) if e not in vistas]; N = q.sample(N, min(6, len(N))); bien = 0
    for e in N:
        o = d.di(" ".join(map(str, e))); m = re.search(r"^= (\d+)", o, re.M); bien += bool(m) and int(m[1]) == f(*e)
        if re.search(r"Es correcto\?[^\n]*$", o): d.di("")          # (no lo corrige: se mide lo que aprendio)
    d.fin(); os.unlink(x); return nom, bien, len(N), preg


def arma():
    viejo = lambda x, y: not os.path.exists(x) or os.path.getmtime(x) < os.path.getmtime(y)
    if viejo(K, os.path.join(AQUI, "maquina.c")): subprocess.run(["gcc", "-O2", "-o", K, "maquina.c"], cwd=AQUI, check=True)
    if viejo(IMG, os.path.join(AQUI, "kernel.asm")): subprocess.run([sys.executable, "ensamblador.py", "kernel.asm", IMG, "-D", "TECLADO=1"], cwd=AQUI, check=True, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    arma()
    sem = sys.argv[1] if len(sys.argv) > 1 else "1"; R = [tarea(t, sem) for t in T]
    for nom, b, n, p in R: print(f"{nom:26s} " + ("no encontro la regla" if b is None else f"{b} de {n} nuevas") + f"   ({p} preguntas)")
    print(f"semilla {sem}: {sum(b is not None and b == n for _, b, n, _ in R)} de {len(R)} tareas con todas bien ; {sum(b or 0 for _, b, _, _ in R)} de {sum(n for _, _, n, _ in R)} entradas nuevas ; {sum(p for *_, p in R) / len(R):.1f} preguntas por tarea")
