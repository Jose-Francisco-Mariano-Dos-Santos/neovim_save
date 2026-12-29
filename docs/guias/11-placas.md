# Placas: ESP32, Arduino e afins

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `:DevCheck` grupo **Placas** (PlatformIO e Python). No Linux,
> seu usuário no grupo `dialout` (`uucp` no Arch) para abrir a porta serial; no
> Windows, o Git (traz o bash). Um cabo USB **de dados** (alguns só carregam).
> **No fim você sabe:** criar um projeto para a sua placa, gravar, ver o monitor
> serial, usar bibliotecas, gravar arquivos na flash, ter o mesmo código em duas
> placas e resolver "a placa não aparece".

Tudo fica em `<leader>E` (também `:Esp <subcomando>`). Por baixo é o PlatformIO; a
lógica está no script `bin/esp` desta config, que também funciona direto no
terminal (`esp ajuda`, `esp up -e uno --porta /dev/ttyUSB0`).

## Placas que ele já conhece

| Família | Placas |
|---|---|
| ESP32 | DevKit, S3, C3, CAM |
| ESP8266 | NodeMCU, D1 mini, ESP-01 |
| Arduino | Uno, Nano, Mega, Leonardo, Micro, Pro Mini, Due |
| Raspberry Pi | Pico, Pico W |
| STM32 | Blue Pill, Nucleo |
| Teensy | 4.x |

"Outra…" aceita qualquer placa do PlatformIO com o framework Arduino
(`:Esp placas stm32` procura pelo nome). O `platformio.ini`, o `main.cpp` e o
`.clangd` saem certos para cada família. Na primeira vez, o PlatformIO baixa o
compilador da placa (pode levar alguns minutos).

## Os atalhos

| Atalho | `:Esp` | Faz |
|---|---|---|
| `<leader>En` | `novo [nome] [placa]` | projeto novo na pasta atual (placa escolhida na lista; padrão `esp32dev`) |
| `<leader>Ei` | `importar [sketch.ino] [placa]` | sketch da Arduino IDE vira projeto (põe o `#include <Arduino.h>`, leva os outros arquivos e a pasta `data/`; se a pasta tem outro nome, leva só o que o sketch inclui e diz o que ficou) |
| `<leader>EN` | `renomear` | renomeia o projeto, levando os arquivos abertos e o `:cd` |
| `<leader>Eb` | `build` | compilar |
| `<leader>Eu` | `upload` | gravar na placa |
| `<leader>Em` | `monitor` | monitor serial |
| `<leader>Eg` | `up` | **gravar e abrir o monitor** (o mais usado) |
| `<leader>Eq` | `parar` | fechar o monitor e liberar a porta para outro programa |
| `<leader>Ee` | `ambiente [nome]` | projeto com várias placas: qual compilar e gravar |
| `<leader>Ea` | `placa [id]` | acrescentar outra placa ao projeto |
| `<leader>Eo` | `porta [porta\|auto]` | fixar a porta serial do projeto |
| `<leader>El` | `lib [buscar\|instalar\|remover\|listar]` | bibliotecas (instalar grava no `lib_deps`) |
| `<leader>Ef` | `fs` | gravar a pasta `data/` na flash (LittleFS/SPIFFS) |
| `<leader>Es` | `tamanho` | quanto de flash e RAM o programa ocupa |
| `<leader>Et` | `teste` | testes da pasta `test/` |
| `<leader>Ex` | `limpar` | apagar o que foi compilado |
| `<leader>EX` | `apagar` | apagar **toda** a flash da placa (pergunta; "Não" vem primeiro) |
| `<leader>EU` | `atualizar` | atualizar plataforma e bibliotecas do projeto |
| `<leader>Ep` | `portas` | portas seriais e qual placa está em cada uma |
| `<leader>Ed` | | (Linux) mostra ao vivo o que o sistema detecta ao plugar a placa: aparece `add …/ttyUSB0`? Fechar a janela encerra |
| `<leader>Ev` | | (Linux) dispositivos USB (`lsusb`) e portas seriais por nome: o chip da placa (CP210x, CH340) aparece? |
| `<leader>EP` | `placas [filtro]` | placas mais usadas; com filtro, todas do PlatformIO |
| `<leader>Ec` | `clangd` | gerar o `compile_commands.json` para o autocompletar |

A placa (`<leader>Ee`) e a porta (`<leader>Eo`) escolhidas ficam guardadas **por
projeto** e valem para tudo. Gravar diz o projeto e a placa; com várias placas e nenhuma
escolhida, ou com um arquivo de fora do projeto aberto, pergunta antes. STM32 por ST-Link,
Pico, Teensy e ESP32 por Wi-Fi (`upload_port` com o IP) gravam sem porta serial. O painel `<leader>r` também reconhece o
`platformio.ini`: `r` grava e abre o monitor, `b` compila, `t` testa, `s` lista as
tarefas do `pio`. O clangd acha os headers do compilador de cada placa (xtensa,
riscv, avr, arm).

## Receita: LED piscando (o "olá mundo" das placas)

1. Crie uma pasta vazia e abra o Neovim nela.
2. `<leader>En` → nome `pisca` → placa (ex.: `esp32dev` ou `uno`).
3. Troque o `src/main.cpp` por:

```cpp
#include <Arduino.h>

const int LED = 2;   // ESP32 DevKit; no Uno use LED_BUILTIN (13)

void setup() {
  pinMode(LED, OUTPUT);
  Serial.begin(115200);
}

void loop() {
  digitalWrite(LED, HIGH);
  Serial.println("aceso");
  delay(500);
  digitalWrite(LED, LOW);
  Serial.println("apagado");
  delay(500);
}
```

4. Ligue a placa no USB e `<leader>Eg`: compila, grava e abre o monitor com "aceso"/"apagado".
5. Vai usar a porta em outro programa (Arduino IDE, um script Python)? `<leader>Eq` libera.

**A velocidade do monitor** precisa ser a mesma do `Serial.begin`. Se aparecer lixo
(`⸮⸮⸮`), acrescente `monitor_speed = 115200` no `platformio.ini`.

## Receita: trazer um sketch da Arduino IDE

1. Abra o `.ino` no Neovim.
2. `<leader>Ei` → escolha a placa.
3. Ele cria o projeto PlatformIO ao lado, com o `.ino` virando `src/main.cpp` (com o
   `#include <Arduino.h>`), os outros arquivos do sketch e a pasta `data/`.
4. `<leader>Eb`: se faltar biblioteca, o erro diz qual; instale com `<leader>El`.

Diferença que pega quem vem da IDE: em `.cpp`, uma função precisa estar **declarada
antes** de ser usada. Se o erro for "was not declared in this scope", mova a função
para cima do `loop()` ou declare o protótipo no topo.

## Receita: usar uma biblioteca

1. `<leader>El` → **buscar** → "DHT sensor".
2. Escolha a da Adafruit → **instalar**: entra no `lib_deps` do `platformio.ini`.
3. `#include <DHT.h>` no código e `<leader>Eb`.

Como fica no `platformio.ini` (dá para editar à mão também):

```ini
[env:esp32dev]
platform = espressif32
board = esp32dev
framework = arduino
monitor_speed = 115200
lib_deps =
    adafruit/DHT sensor library
```

## Receita: sensor mandando dados para uma API

1. Suba uma API com banco ([Projetos](02-projetos.md#receita-api-com-banco-do-zero)) com uma rota `POST /leituras`.
2. No ESP32, conecte ao Wi-Fi e envie a leitura a cada minuto:

```cpp
#include <WiFi.h>
#include <HTTPClient.h>

void setup() {
  Serial.begin(115200);
  WiFi.begin("MinhaRede", "senha-do-wifi");
  while (WiFi.status() != WL_CONNECTED) delay(500);
  Serial.println(WiFi.localIP());
}

void loop() {
  HTTPClient http;
  http.begin("http://192.168.0.10:8080/leituras");   // IP do seu PC na rede
  http.addHeader("Content-Type", "application/json");
  int codigo = http.POST("{\"temperatura\": " + String(temperatureRead()) + "}");
  Serial.printf("HTTP %d\n", codigo);
  http.end();
  delay(60000);
}
```

3. `<leader>Eg` e veja `HTTP 201` no monitor. A API precisa escutar em `0.0.0.0`
   ([Mostrar no celular](05-web-e-apis.md#mostrar-no-celular): mesma regra).
4. `<leader>Dd` → o banco: as leituras chegando.
5. Publicou a API ([Publicar](06-publicar.md))? Troque a URL pela `https://…` e a placa manda de qualquer lugar.

Não deixe a senha do Wi-Fi no repositório: ponha num `include/segredos.h` listado no `.gitignore`.

## Receita: página web servida pela própria placa

1. Crie `data/index.html` no projeto — uma página simples já serve:

   ```html
   <!doctype html><meta charset="utf-8"><title>ESP</title>
   <h1>Olá da placa</h1>
   <p>Temperatura: <span id="t">—</span> °C</p>
   <script>setInterval(async()=>{t.textContent=await (await fetch('/temp')).text()},1000)</script>
   ```

2. No código, sirva com `WebServer` + `LittleFS` (`server.serveStatic("/", LittleFS, "/index.html")`)
   e responda `/temp` com a leitura do sensor.
3. `<leader>Ef` grava a pasta `data/` na flash; `<leader>Eg` grava o programa.
4. Abra o IP que aparece no monitor, do celular na mesma rede.

## Receita: o mesmo código em duas placas

1. `<leader>Ea` → `uno`: o `platformio.ini` ganha um segundo `[env:uno]`.
2. Use `#ifdef ESP32` / `#else` no código para o que muda (pinos, Wi-Fi).
3. `<leader>Ee` escolhe qual compilar e gravar; `<leader>Eo` fixa a porta de cada
   uma quando as duas estão ligadas ao mesmo tempo.
4. `<leader>Es` em cada ambiente: compare quanto de flash/RAM cada placa usa.

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| A placa não aparece | `<leader>Ep` primeiro. No Linux, `<leader>Ed` (plugue e veja se o sistema detecta) e `<leader>Ev` (o chip está no USB?). Cabo só de carga? Outra porta USB? No ESP32, alguns precisam do driver CP210x/CH340 (Windows/macOS) |
| "Permission denied" na porta (Linux) | seu usuário fora do grupo `dialout` (`uucp` no Arch): o `:DevCheck` mostra e corrige; saia e entre na sessão de novo |
| "port is busy" | o monitor ainda está aberto (`<leader>Eq`) ou outro programa usa a porta |
| ESP32 não grava ("Failed to connect") | segure o botão **BOOT** quando aparecer "Connecting…" |
| Monitor com caracteres estranhos | `monitor_speed` diferente do `Serial.begin` |
| Autocompletar não acha `Arduino.h` | `<leader>Ec` gera o `compile_commands.json` |
| Programa grande demais | `<leader>Es` mostra o uso; no ESP32, troque o esquema de partição no `platformio.ini` |
| Placa travada num programa ruim | `<leader>EX` apaga toda a flash e você grava de novo |

## Ideias para mostrar

- Foto da montagem + GIF do monitor serial + esquema de ligação (pino → componente) numa tabela no README.
- Estação de sensores com painel web: [Ideias de projetos](09-ideias-de-projetos.md#estação-de-sensores-com-painel).
- O mesmo firmware em ESP32 e Uno, com a tabela de `<leader>Es` das duas: mostra que você pensa em recursos.

## Pratique

- [ ] Pisque o LED e mude o ritmo: `<leader>Eg` grava e abre o monitor
- [ ] Sem placa: crie um projeto com `<leader>En`, compile com `<leader>Eb` e veja o tamanho com `<leader>Es`
- [ ] Imprima um contador no monitor serial e feche com `<leader>Eq`
- [ ] Acrescente uma segunda placa com `<leader>Ea` e compare o uso de memória

> [!TIP]
> **A fundo, no manual:** [PlatformIO](../manual/placas/01-platformio.md)

---

[← Anterior: Bancos de dados](10-bancos-de-dados.md) · [Índice](00-indice.md) · [Próximo: Java e Spring →](12-java-spring.md)
