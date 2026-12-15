#!/bin/bash
# uso: bootrun.sh semilla maxgen [extra -D ...]
s=$1; g=$2; shift 2
python3 ensamblador.py kernel.asm /tmp/w/a/b_$s.img -D MODO=1 -D SEED0=$s -D NMIS=8 -D MAX_GEN=$g "$@" > /dev/null || exit 1
for i in $(seq 1 12); do
  timeout 900 /tmp/maquina_c /tmp/w/a/b_$s.img --max-pasos 2000000000 > /tmp/w/a/b_${s}_$i.txt 2>&1
  if ! grep -q "límite de 2000000000" /tmp/w/a/b_${s}_$i.txt; then echo "semilla $s: completa en $i arranques"; break; fi
done
