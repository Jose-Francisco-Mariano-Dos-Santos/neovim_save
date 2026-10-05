#!/usr/bin/env bash
# Placas com o PlatformIO DE VERDADE (baixa compilador, compila; não grava em
# placa nenhuma). Roda nos três sistemas (no Windows, pelo bash do Git):
#   - no CI:        .github/workflows/placas.yml (à mão, na aba Actions)
#   - em container: bash tests/placas.sh
#
#   bash tests/placas-real.sh rapido     só o que não baixa compilador
#   bash tests/placas-real.sh uno        + projeto Arduino Uno completo (~100 MB)
#   bash tests/placas-real.sh completo   + ESP32 (~1 GB, vários minutos)
set -uo pipefail
MODO="${1:-rapido}"
ESP="$(cd "$(dirname "$0")/.." && pwd)/bin/esp"
esp() { bash "$ESP" "$@"; }
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
cd "$W"

PASSOU=0 FALHOU=0
ok() { PASSOU=$((PASSOU + 1)); echo "  ok    $1"; }
falha() { FALHOU=$((FALHOU + 1)); echo "  FALHA $1"; [[ -n "${2:-}" ]] && echo "$2" | tail -25 | sed 's/^/        /'; return 0; }
# confere "descrição" comando…  (mostra o fim da saída se falhar)
confere() {
  local nome="$1" saida
  shift
  if saida="$("$@" 2>&1)"; then ok "$nome"; else falha "$nome" "$saida"; fi
}
secao() { echo; echo "== $1"; }

PY=""
for c in python3 python py; do
  if command -v "$c" >/dev/null && "$c" -c "" >/dev/null 2>&1; then PY="$c"; break; fi
done

# o compile_commands.json aponta para um compilador que existe (é o que o clangd precisa)
compilador_existe() {
  "$PY" - "$1" <<'PYEOF'
import json, os, shlex, sys
db = json.load(open(sys.argv[1]))
assert db, "compile_commands.json vazio"
cmd = db[0]["command"]
exe = cmd.split(" ")[0].strip('"')
if not (os.path.isfile(exe) or os.path.isfile(exe + ".exe")):
    sys.exit("compilador não é um caminho que existe: " + exe)
PYEOF
}

secao "PlatformIO de verdade ($(uname -s), bash $BASH_VERSION, modo $MODO)"
confere "pio está no PATH e roda" pio --version
confere "python encontrado ($PY)" test -n "$PY"
saida="$(esp placas 2>&1)"
[[ "$saida" == *megaatmega2560* ]] && ok "esp placas: lista própria" || falha "esp placas: lista própria" "$saida"
saida="$(esp placas uno 2>&1)"
[[ "$saida" == *atmega328p* || "$saida" == *ATMEGA328P* ]] && ok "esp placas <filtro>: pio boards de verdade" || falha "esp placas <filtro>" "$saida"
if saida="$(esp novo t_nao naoexiste999 2>&1)"; then
  falha "placa que não existe é recusada" "$saida"
elif [[ "$saida" == *"não existe"* && ! -e t_nao ]]; then
  ok "placa que não existe é recusada (resposta real do pio boards), sem criar pasta"
else
  falha "placa que não existe: mensagem ou pasta errada" "$saida"
fi
confere "esp portas: diagnóstico sem placa ligada não dá erro" esp portas
confere "esp portas --lista" esp portas --lista

if [[ "$MODO" == uno || "$MODO" == completo ]]; then
  secao "Arduino Uno: criar, compilar, segunda placa, biblioteca, importar, renomear"
  confere "esp novo t_uno uno (baixa o compilador AVR)" esp novo t_uno uno
  confere "compile_commands.json com o compilador em caminho que existe" compilador_existe t_uno/compile_commands.json
  cd t_uno
  confere "esp build" esp build
  confere "firmware gerado" test -f .pio/build/uno/firmware.hex
  saida="$(esp tamanho 2>&1)"
  [[ $? -eq 0 ]] && ok "esp tamanho" || falha "esp tamanho" "$saida"
  # placa fora da lista: a plataforma vem do pio boards --json-output de verdade
  confere "esp placa diecimilaatmega328 (fora da lista)" esp placa diecimilaatmega328
  grep -q "platform = atmelavr" platformio.ini && [[ "$(esp ambientes | wc -l | tr -d ' ')" == 2 ]] &&
    ok "plataforma descoberta pelo pio; projeto com 2 ambientes" || falha "segunda placa no platformio.ini" "$(cat platformio.ini)"
  confere "esp build -e diecimilaatmega328" esp build -e diecimilaatmega328
  confere "firmware só da placa pedida" test -f .pio/build/diecimilaatmega328/firmware.hex
  confere "esp lib instalar bblanchon/ArduinoJson" esp lib instalar bblanchon/ArduinoJson
  grep -q "ArduinoJson" platformio.ini && ok "biblioteca gravada no lib_deps" || falha "lib_deps" "$(cat platformio.ini)"
  cat >src/main.cpp <<'CPP'
#include <Arduino.h>
#include <ArduinoJson.h>

void setup() {
    Serial.begin(115200);
    JsonDocument doc;
    doc["ok"] = true;
    serializeJson(doc, Serial);
}

void loop() {}
CPP
  confere "compila usando a biblioteca instalada" esp build -e uno
  confere "esp lib listar" esp lib listar
  confere "esp lib remover" esp lib remover bblanchon/ArduinoJson
  confere "esp limpar" esp limpar
  cd ..
  mkdir Pisca
  printf 'void setup() { pinMode(LED_BUILTIN, OUTPUT); }\nvoid loop() { digitalWrite(LED_BUILTIN, HIGH); delay(100); }\n' >Pisca/Pisca.ino
  confere "esp importar Pisca/Pisca.ino uno pisca_pio" esp importar Pisca/Pisca.ino uno pisca_pio
  confere "sketch importado compila" bash -c "cd pisca_pio && bash '$ESP' build"
  confere "esp renomear pisca_pio pisca2 (refaz o compile_commands.json)" esp renomear pisca_pio pisca2
  confere "compile_commands.json do projeto renomeado aponta para a pasta nova" grep -q "pisca2" pisca2/compile_commands.json
fi

if [[ "$MODO" == completo ]]; then
  secao "ESP32: criar e compilar"
  confere "esp novo t_esp esp32dev (baixa o compilador xtensa)" esp novo t_esp esp32dev
  confere "compile_commands.json com o compilador em caminho que existe" compilador_existe t_esp/compile_commands.json
  confere "esp build" bash -c "cd t_esp && bash '$ESP' build"
  confere "firmware gerado" test -f t_esp/.pio/build/esp32dev/firmware.bin
fi

echo
echo "$PASSOU ok, $FALHOU falha(s) · placas de verdade ($(uname -s))"
[[ $FALHOU -eq 0 ]]
