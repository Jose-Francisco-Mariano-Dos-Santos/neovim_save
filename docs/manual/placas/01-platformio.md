# PlatformIO e depuração de placas

[← Manual](../00-indice.md) · Guia: [Placas](../../guias/11-placas.md)

> [!NOTE]
> `<leader>E` compila, grava e monitora. O que decide o resultado está no
> `platformio.ini`: esta página mostra o que pôr nele e como achar um travamento.

## `platformio.ini` completo

```ini
[platformio]
default_envs = esp32

[env]                                  ; vale para todas as placas
framework = arduino
monitor_speed = 115200
lib_deps =
    bblanchon/ArduinoJson @ ^7.0.0

[env:esp32]
platform = espressif32 @ 6.9.0         ; versão exata
board = esp32dev
monitor_filters = esp32_exception_decoder, time
build_flags =
    -D VERSAO=\"1.2\"
    -D CORE_DEBUG_LEVEL=3
board_build.filesystem = littlefs
board_build.partitions = min_spiffs.csv

[env:uno]
platform = atmelavr
board = uno
```

| Opção | Resolve |
|---|---|
| `build_flags = -D NOME=valor` | constantes sem mexer no código |
| `monitor_filters = esp32_exception_decoder` | traduz o *backtrace* para arquivo e linha |
| `board_build.partitions` | "programa grande demais": divide a flash de outro jeito |
| `upload_speed = 921600` | grava mais rápido (baixe para 115200 se falhar) |
| `upload_protocol = espota` e `upload_port = 192.168.0.50` | grava por Wi-Fi |
| `lib_ignore` / `lib_extra_dirs` | biblioteca em conflito / as suas |
| `extends = env:esp32` | copia outro ambiente |
| `test_ignore` | testes que não servem para esta placa |

## Comandos `pio`

| Comando | Faz |
|---|---|
| `pio run -e esp32 -t upload -t monitor` | compila, grava e abre o monitor |
| `pio run -t menuconfig` | opções do ESP-IDF (só com esse framework) |
| `pio run -v` | mostra as linhas do compilador |
| `pio pkg list` / `outdated` / `update` | bibliotecas |
| `pio check` | análise estática |
| `pio test -e native` | testa **no PC**, sem placa |
| `pio device list` | portas |
| `pio device monitor -f time -f log2file` | com hora, gravando em arquivo |

## Ler um travamento do ESP32

```text
Guru Meditation Error: Core 1 panic'ed (LoadProhibited). Exception was unhandled.
EXCVADDR: 0x00000000
Backtrace: 0x400d1234:0x3ffb1f50 0x400d5678:0x3ffb1f70
```

| Mensagem | Causa |
|---|---|
| `LoadProhibited` / `StoreProhibited` | leu / escreveu num ponteiro inválido (`EXCVADDR` perto de 0 = nulo) |
| `Stack canary watchpoint triggered` | estourou a pilha da tarefa: aumente, ou tire vetores grandes de dentro da função |
| `Task watchdog got triggered` | um laço sem `delay()` nem `yield()` |
| `Interrupt wdt timeout` | trabalho demais dentro da interrupção |
| `Brownout detector was triggered` | **energia**: cabo ou fonte fraca, não é o código |
| `rst:0x10 (RTCWDT_RTC_RESET)` em laço | flash ou pino de boot com ligação errada |

Com o filtro `esp32_exception_decoder` e `build_type = debug`, o *backtrace* já sai
com função e linha.

## Código que não trava

**`millis()` no lugar de `delay()`:**

```cpp
unsigned long antes = 0;
void loop() {
  if (millis() - antes >= 1000) {   // a subtração funciona até quando o contador vira
    antes = millis();
    lerSensor();
  }
  verBotao();                        // continua respondendo
}
```

**Interrupção: só marque, trate no `loop()`:**

```cpp
volatile bool apertou = false;
void IRAM_ATTR aoApertar() { apertou = true; }
```

| Hábito | Por quê |
|---|---|
| `F("texto")` no Uno | o texto fica na flash; ele só tem 2 KB de RAM |
| evite `String` crescendo num laço | pica a memória até faltar |
| `ESP.getFreeHeap()` no monitor | se só diminui, há vazamento |
| `INPUT_PULLUP` em botão | sem resistor: solto = `HIGH`, apertado = `LOW` |

> [!WARNING]
> Os pinos do ESP32 aguentam **3,3 V**, não 5 V. GPIO 34 a 39 só servem para entrada, 6
> a 11 são da flash, e 0, 2, 12 e 15 mudam o modo de início. O ADC2 (GPIO 4, 13, 25…)
> não funciona com o Wi-Fi ligado.

## Economizar bateria

```cpp
esp_sleep_enable_timer_wakeup(10ULL * 60 * 1000000);  // 10 minutos
esp_deep_sleep_start();                               // acorda começando do setup()
```

`RTC_DATA_ATTR int contador = 0;` guarda o valor durante o sono.

## Pratique

- [ ] Fixe a versão da plataforma no `platformio.ini`
- [ ] Provoque um ponteiro nulo e leia o *backtrace* traduzido
- [ ] Troque um `delay()` por `millis()`

---

[← VPN e Tor](../rede/03-vpn-e-tor.md) · [Manual](../00-indice.md) · [Maven, Gradle e JVM →](../java/01-maven-e-gradle.md)
