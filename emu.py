#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Emulador con terminal (MMIO) para la arquitectura de ensam.py
Direcciones de E/S:
  0x7F00 (ST) -> imprimir carácter ASCII
  0x7F01 (ST) -> imprimir entero (con signo)
  0x7F02 (LD) -> leer una tecla (devuelve código ASCII)

Uso:
  python emu.py disco.img [-q] [--trace] [--debug] [--mem dir [n]]
"""
import struct
import sys

OPS = ["HALT", "LI", "LUI", "MOV", "ADD", "SUB", "MUL", "AND", "OR", "XOR", "SHL", "SHR",
       "MOD", "SLT", "SEQ", "DIV", "ADDI", "MULI", "ANDI", "ORI", "XORI", "SHLI", "SHRI",
       "MODI", "SLTI", "SEQI", "DIVI", "LD", "ST", "JMP", "JZ", "JNZ", "CALL", "CALLR",
       "RET", "JR"]

MEM_SIZE = 65536
IO_CHAR = 0x7F00
IO_INT  = 0x7F01
IO_KEY  = 0x7F02


def s16(x):
    return x - 0x10000 if x & 0x8000 else x


def s32(x):
    return x - 0x100000000 if x & 0x80000000 else x


def leer_tecla():
    if not sys.stdin.isatty():
        ch = sys.stdin.read(1)
        return ord(ch) if ch else 0
    import termios
    import tty
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setcbreak(fd)
        ch = sys.stdin.read(1)
        return ord(ch) if ch else 0
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)


def decodificar(w):
    op_id = w >> 24
    op = OPS[op_id] if op_id < len(OPS) else f"OP?({op_id})"
    rd = (w >> 20) & 0xF
    rs = (w >> 16) & 0xF
    imm = w & 0xFFFF
    return op, rd, rs, imm


def desensamblar(w):
    op, rd, rs, imm = decodificar(w)
    if op in ("HALT", "RET"):
        return op
    if op in ("CALLR", "JR"):
        return f"{op} r{rs}"
    if op == "CALL":
        return f"{op} {imm}"
    if op == "JMP":
        return f"{op} {s16(imm):+d}"
    if op in ("JZ", "JNZ"):
        return f"{op} r{rd}, {s16(imm):+d}"
    if op in ("LD", "ST"):
        return f"{op} r{rd}, r{rs}, {s16(imm)}"
    if op in ("LI", "LUI", "ADDI", "MULI", "SLTI", "SEQI", "DIVI", "MODI"):
        return f"{op} r{rd}, {s16(imm)}"
    if op in ("ANDI", "ORI", "XORI", "SHLI", "SHRI"):
        return f"{op} r{rd}, 0x{imm:X}"
    return f"{op} r{rd}, r{rs}"


class CPU:
    def __init__(self, img_path):
        with open(img_path, "rb") as f:
            data = f.read()
        palabras = list(struct.unpack(f"<{len(data) // 4}I", data))
        if len(palabras) > IO_CHAR:
            raise RuntimeError("La imagen invade la zona de E/S (0x7F00)")
        self.mem = palabras + [0] * (MEM_SIZE - len(palabras))
        self.reg = [0] * 16
        self.reg[15] = IO_CHAR  # sp crece hacia abajo desde debajo de 0x7F00
        self.pc = 0
        self.halted = False
        self.ciclos = 0

    def paso(self):
        if self.halted:
            return
        if not (0 <= self.pc < len(self.mem)):
            raise RuntimeError(f"PC fuera de rango: {self.pc}")

        w = self.mem[self.pc]
        op, rd, rs, imm = decodificar(w)
        self.pc += 1
        self.ciclos += 1
        r = self.reg

        if op == "HALT":
            self.halted = True
        elif op == "LI":
            r[rd] = s16(imm) & 0xFFFFFFFF
        elif op == "LUI":
            r[rd] = (imm << 16) & 0xFFFFFFFF
        elif op == "MOV":
            r[rd] = r[rs]
        elif op == "ADD":
            r[rd] = (r[rd] + r[rs]) & 0xFFFFFFFF
        elif op == "SUB":
            r[rd] = (r[rd] - r[rs]) & 0xFFFFFFFF
        elif op == "MUL":
            r[rd] = (r[rd] * r[rs]) & 0xFFFFFFFF
        elif op == "AND":
            r[rd] = r[rd] & r[rs]
        elif op == "OR":
            r[rd] = r[rd] | r[rs]
        elif op == "XOR":
            r[rd] = r[rd] ^ r[rs]
        elif op == "SHL":
            r[rd] = (r[rd] << (r[rs] & 31)) & 0xFFFFFFFF
        elif op == "SHR":
            r[rd] = (r[rd] >> (r[rs] & 31)) & 0xFFFFFFFF
        elif op == "DIV":
            if r[rs] == 0:
                raise ZeroDivisionError("División por cero")
            r[rd] = int(s32(r[rd]) / s32(r[rs])) & 0xFFFFFFFF
        elif op == "MOD":
            if r[rs] == 0:
                raise ZeroDivisionError("Módulo por cero")
            a, b = s32(r[rd]), s32(r[rs])
            r[rd] = (a - int(a / b) * b) & 0xFFFFFFFF
        elif op == "SLT":
            r[rd] = 1 if s32(r[rd]) < s32(r[rs]) else 0
        elif op == "SEQ":
            r[rd] = 1 if r[rd] == r[rs] else 0
        elif op == "ADDI":
            r[rd] = (r[rd] + s16(imm)) & 0xFFFFFFFF
        elif op == "MULI":
            r[rd] = (r[rd] * s16(imm)) & 0xFFFFFFFF
        elif op == "ANDI":
            r[rd] = r[rd] & imm
        elif op == "ORI":
            r[rd] = r[rd] | imm
        elif op == "XORI":
            r[rd] = r[rd] ^ imm
        elif op == "SHLI":
            r[rd] = (r[rd] << (imm & 31)) & 0xFFFFFFFF
        elif op == "SHRI":
            r[rd] = (r[rd] >> (imm & 31)) & 0xFFFFFFFF
        elif op == "DIVI":
            d = s16(imm)
            if d == 0:
                raise ZeroDivisionError("División por cero")
            r[rd] = int(s32(r[rd]) / d) & 0xFFFFFFFF
        elif op == "MODI":
            d = s16(imm)
            if d == 0:
                raise ZeroDivisionError("Módulo por cero")
            a = s32(r[rd])
            r[rd] = (a - int(a / d) * d) & 0xFFFFFFFF
        elif op == "SLTI":
            r[rd] = 1 if s32(r[rd]) < s16(imm) else 0
        elif op == "SEQI":
            r[rd] = 1 if s32(r[rd]) == s16(imm) else 0
        elif op == "LD":
            addr = (r[rs] + s16(imm)) & 0xFFFFFFFF
            if addr == IO_KEY:
                r[rd] = leer_tecla()
            else:
                r[rd] = self.mem[addr]
        elif op == "ST":
            addr = (r[rs] + s16(imm)) & 0xFFFFFFFF
            if addr == IO_CHAR:
                sys.stdout.write(chr(r[rd] & 0xFF))
                sys.stdout.flush()
            elif addr == IO_INT:
                sys.stdout.write(str(s32(r[rd])))
                sys.stdout.flush()
            else:
                self.mem[addr] = r[rd]
        elif op == "JMP":
            self.pc = (self.pc + s16(imm)) & 0xFFFFFFFF
        elif op == "JZ":
            if r[rd] == 0:
                self.pc = (self.pc + s16(imm)) & 0xFFFFFFFF
        elif op == "JNZ":
            if r[rd] != 0:
                self.pc = (self.pc + s16(imm)) & 0xFFFFFFFF
        elif op == "CALL":
            r[14] = self.pc
            self.pc = imm
        elif op == "CALLR":
            r[14] = self.pc
            self.pc = r[rs]
        elif op == "RET":
            self.pc = r[14]
        elif op == "JR":
            self.pc = r[rs]
        else:
            raise RuntimeError(f"Opcode desconocido: {op}")

        r[0] = 0

    def mostrar_regs(self):
        print(f"PC={self.pc}  ciclos={self.ciclos}  halted={self.halted}")
        for i in range(0, 16, 4):
            fila = []
            for j in range(i, i + 4):
                alias = {14: "(lr)", 15: "(sp)"}.get(j, "    ")
                fila.append(f"r{j:<2}{alias}={self.reg[j]:10d} (0x{self.reg[j]:08x})")
            print("  " + "  ".join(fila))

    def mostrar_mem(self, inicio, cant=8):
        for addr in range(inicio, min(inicio + cant, len(self.mem))):
            v = self.mem[addr]
            print(f"  mem[{addr}] = {v} (0x{v:08x}) | {desensamblar(v)}")


def modo_debug(cpu):
    bps = set()
    print("Modo debug: [Enter/s] paso | [c] continuar | [reset] reiniciar PC | [r] regs | [m dir [n]] mem | [w dir val] escribir | [b dir] bp | [q] salir")
    while True:
        print(f"[{cpu.pc:4d}] {desensamblar(cpu.mem[cpu.pc])}" if not cpu.halted else "[HALT]")
        try:
            cmd = input("emu> ").strip().split()
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not cmd or cmd[0] == "s":
            if not cpu.halted:
                cpu.paso()
        elif cmd[0] == "c":
            while not cpu.halted:
                cpu.paso()
                if cpu.pc in bps:
                    print(f"* Breakpoint en {cpu.pc}")
                    break
        elif cmd[0] == "reset":
            cpu.pc = 0
            cpu.halted = False
            cpu.ciclos = 0
            print("  CPU reiniciado a PC=0")
        elif cmd[0] == "r":
            cpu.mostrar_regs()
        elif cmd[0] == "m" and len(cmd) >= 2:
            addr = int(cmd[1], 0)
            n = int(cmd[2], 0) if len(cmd) >= 3 else 8
            cpu.mostrar_mem(addr, n)
        elif cmd[0] == "w" and len(cmd) >= 3:
            addr, val = int(cmd[1], 0), int(cmd[2], 0) & 0xFFFFFFFF
            cpu.mem[addr] = val
            print(f"  mem[{addr}] = {val}")
        elif cmd[0] == "b" and len(cmd) >= 2:
            addr = int(cmd[1], 0)
            if addr in bps:
                bps.remove(addr)
                print(f"  Breakpoint quitado de {addr}")
            else:
                bps.add(addr)
                print(f"  Breakpoint puesto en {addr}")
        elif cmd[0] == "q":
            break
        else:
            print("Comando no reconocido")


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)

    img = args[0]
    trace = "--trace" in args
    debug = "--debug" in args or "-d" in args
    quiet = "-q" in args or "--quiet" in args
    max_ciclos = 1_000_000
    mem_ver = None

    i = 1
    while i < len(args):
        if args[i] == "--max" and i + 1 < len(args):
            max_ciclos = int(args[i + 1], 0)
            i += 2
        elif args[i] == "--mem" and i + 1 < len(args):
            addr = int(args[i + 1], 0)
            cant = int(args[i + 2], 0) if i + 2 < len(args) and not args[i + 2].startswith("-") else 1
            mem_ver = (addr, cant)
            i += 3 if (i + 2 < len(args) and not args[i + 2].startswith("-")) else 2
        else:
            i += 1

    cpu = CPU(img)

    if debug:
        modo_debug(cpu)
        return

    while not cpu.halted and (max_ciclos == 0 or cpu.ciclos < max_ciclos):
        if trace:
            print(f"[{cpu.pc:4d}] {desensamblar(cpu.mem[cpu.pc])}")
        cpu.paso()

    if not cpu.halted:
        print(f"AVISO: detenido al llegar a {max_ciclos} ciclos.")

    if not quiet:
        cpu.mostrar_regs()
    if mem_ver:
        print("Memoria:")
        cpu.mostrar_mem(*mem_ver)


if __name__ == "__main__":
    main()
