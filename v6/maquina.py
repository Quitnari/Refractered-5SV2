#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
MÁQUINA  -  lo ÚNICO que Python hace cuando el sistema corre.
Es un procesador + un disco + una consola. No valida, no protege, no decide:
si una instrucción es legal, la ejecuta. Toda la seguridad y toda la lógica
(planificar, verificar, evolucionar, guardar) están en el código del disco.

Contrato de hardware (para portarlo a una PC real):
  - Palabras de 32 bits. Memoria de 65536 palabras. 16 registros (r0 = 0).
  - Arranque: se copia el sector 0 del disco (256 palabras) a la dirección 0
    y se empieza a ejecutar ahí.
  - Dispositivos mapeados en memoria (direcciones >= 0xFF00):
      0xFF00 DISK_CMD   escribir 1 = leer sector, 2 = escribir sector
      0xFF01 DISK_SEC   número de sector (256 palabras por sector)
      0xFF02 DISK_ADDR  dirección de memoria del bloque (DMA)
      0xFF10 CON_OUT    escribir un carácter
      0xFF20 POWER      escribir algo = apagar
      0xFF30 CLOCK      leer = nº de instrucciones ejecutadas

Uso:  python3 maquina.py disco.img [--max-pasos N]
"""
import argparse
import struct
import sys

M32 = 0xFFFFFFFF
SECTOR = 256
DISK_CMD, DISK_SEC, DISK_ADDR, CON_OUT, POWER, CLOCK = 0xFF00, 0xFF01, 0xFF02, 0xFF10, 0xFF20, 0xFF30


class Maquina:
    def __init__(self, ruta):
        self.ruta = ruta
        datos = open(ruta, "rb").read()
        n = len(datos) // 4
        self.disco = list(struct.unpack(f"<{n}I", datos[:n * 4]))
        self.mem = [0] * 65536
        self.r = [0] * 16
        self.pc = 0
        self.pasos = 0
        self.on = True
        self.sec = self.dir = 0

    # ---- disco
    def disco_cmd(self, cmd):
        base = self.sec * SECTOR
        if cmd == 1:
            for i in range(SECTOR):
                j = base + i
                self.mem[(self.dir + i) & 0xFFFF] = self.disco[j] if j < len(self.disco) else 0
        elif cmd == 2:
            if len(self.disco) < base + SECTOR:
                self.disco.extend([0] * (base + SECTOR - len(self.disco)))
            for i in range(SECTOR):
                self.disco[base + i] = self.mem[(self.dir + i) & 0xFFFF]

    def guardar_disco(self):
        with open(self.ruta, "wb") as f:
            f.write(struct.pack(f"<{len(self.disco)}I", *self.disco))

    # ---- dispositivos
    def dev_escribir(self, a, v):
        if a == DISK_CMD:
            self.disco_cmd(v)
        elif a == DISK_SEC:
            self.sec = v
        elif a == DISK_ADDR:
            self.dir = v & 0xFFFF
        elif a == CON_OUT:
            sys.stdout.write(chr(v) if v < 0x110000 else "?")
        elif a == POWER:
            self.on = False

    def dev_leer(self, a):
        return self.pasos & M32 if a == CLOCK else 0

    # ---- arranque y ejecución
    def arrancar(self):
        for i in range(SECTOR):
            self.mem[i] = self.disco[i] if i < len(self.disco) else 0
        self.pc = 0

    def ejecutar(self, max_pasos):
        mem, r, pc = self.mem, self.r, self.pc
        n = 0
        base = self.pasos
        while self.on and n < max_pasos:
            w = mem[pc]
            pc = (pc + 1) & 0xFFFF
            n += 1
            op, rd, rs, imm = w >> 24, (w >> 20) & 15, (w >> 16) & 15, w & 0xFFFF
            simm = imm - 65536 if imm & 0x8000 else imm
            if op == 27:                                   # LD
                a = (r[rs] + simm) & 0xFFFF
                if a >= 0xFF00:
                    self.pasos = base + n          # el reloj debe reflejar las instrucciones ejecutadas hasta ahora
                    r[rd] = self.dev_leer(a)
                else:
                    r[rd] = mem[a]
            elif op == 28:                                 # ST
                a = (r[rs] + simm) & 0xFFFF
                if a >= 0xFF00:
                    self.pasos = base + n
                    self.dev_escribir(a, r[rd])
                else:
                    mem[a] = r[rd]
            elif op == 1:   r[rd] = imm                    # LI
            elif op == 3:   r[rd] = r[rs]                  # MOV
            elif op == 16:  r[rd] = (r[rd] + simm) & M32   # ADDI
            elif op == 4:   r[rd] = (r[rd] + r[rs]) & M32
            elif op == 5:   r[rd] = (r[rd] - r[rs]) & M32
            elif op == 29:  pc = (pc + simm) & 0xFFFF      # JMP
            elif op == 30:                                 # JZ
                if r[rd] == 0:
                    pc = (pc + simm) & 0xFFFF
            elif op == 31:                                 # JNZ
                if r[rd] != 0:
                    pc = (pc + simm) & 0xFFFF
            elif op == 13:  r[rd] = int(r[rd] < r[rs])     # SLT
            elif op == 24:  r[rd] = int(r[rd] < imm)       # SLTI
            elif op == 14:  r[rd] = int(r[rd] == r[rs])    # SEQ
            elif op == 25:  r[rd] = int(r[rd] == imm)      # SEQI
            elif op == 6:   r[rd] = (r[rd] * r[rs]) & M32
            elif op == 7:   r[rd] &= r[rs]
            elif op == 8:   r[rd] |= r[rs]
            elif op == 9:   r[rd] ^= r[rs]
            elif op == 10:  r[rd] = (r[rd] << (r[rs] & 31)) & M32
            elif op == 11:  r[rd] >>= (r[rs] & 31)
            elif op == 12:  r[rd] = r[rd] % r[rs] if r[rs] else 0
            elif op == 15:  r[rd] = r[rd] // r[rs] if r[rs] else 0
            elif op == 2:   r[rd] = imm << 16              # LUI
            elif op == 17:  r[rd] = (r[rd] * imm) & M32
            elif op == 18:  r[rd] &= imm
            elif op == 19:  r[rd] |= imm
            elif op == 20:  r[rd] ^= imm
            elif op == 21:  r[rd] = (r[rd] << (imm & 31)) & M32
            elif op == 22:  r[rd] >>= (imm & 31)
            elif op == 23:  r[rd] = r[rd] % imm if imm else 0
            elif op == 26:  r[rd] = r[rd] // imm if imm else 0
            elif op == 32:  r[14] = pc; pc = imm           # CALL
            elif op == 33:  r[14] = pc; pc = r[rs] & 0xFFFF  # CALLR
            elif op == 34:  pc = r[14] & 0xFFFF            # RET
            elif op == 35:  pc = r[rs] & 0xFFFF            # JR
            elif op == 0:   self.on = False                # HALT
            else:
                sys.stdout.write(f"\n[MÁQUINA] instrucción ilegal {w:#010x} en {pc - 1:#06x}\n")
                self.on = False
            r[0] = 0
        self.pc = pc
        self.pasos = base + n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("disco")
    ap.add_argument("--max-pasos", type=int, default=2_000_000_000)
    a = ap.parse_args()
    m = Maquina(a.disco)
    m.arrancar()
    try:
        m.ejecutar(a.max_pasos)
    finally:
        sys.stdout.flush()
        m.guardar_disco()
    if m.on:
        print(f"\n[MÁQUINA] límite de {a.max_pasos} pasos alcanzado; disco guardado.")


if __name__ == "__main__":
    main()
