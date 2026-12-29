# Go e Rust

[← Manual](../00-indice.md) · Guia: [Projetos](../../guias/02-projetos.md)

> [!NOTE]
> As duas linguagens trazem formatador, testes e documentação na mesma ferramenta.
> `<leader>rr` e `<leader>rt` usam `go` e `cargo` por baixo.

## Go

| Comando | Faz |
|---|---|
| `go mod tidy` | acerta as dependências |
| `go get pacote@v1.2.3` | escolhe a versão |
| `go mod why -m pacote` | por que ele está aqui |
| `go vet ./...` | erros que compilam |
| `go doc net/http.Server` | documentação no terminal |
| `CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -o app .` | executável único **para outra máquina** |
| `go build -ldflags='-s -w'` | menor, sem símbolos |

### Testes

| Comando | Faz |
|---|---|
| `go test ./...` | tudo |
| `go test -run 'TestSoma/negativos' ./calc` | um caso |
| `go test -race ./...` | **corridas** entre goroutines: use sempre no CI |
| `go test -count=1 ./...` | ignora o resultado guardado |
| `go test -coverprofile=c.out ./... && go tool cover -html=c.out` | o que não é testado |
| `go test -bench . -benchmem` | tempo e alocações |
| `go test -fuzz FuzzLer ./leitor` | entradas inventadas até quebrar |

```go
func TestSoma(t *testing.T) {
	casos := map[string]struct{ a, b, quer int }{
		"positivos": {1, 2, 3},
		"negativos": {-1, -2, -3},
	}
	for nome, c := range casos {
		t.Run(nome, func(t *testing.T) {
			if deu := Soma(c.a, c.b); deu != c.quer {
				t.Errorf("Soma(%d, %d) = %d, quer %d", c.a, c.b, deu, c.quer)
			}
		})
	}
}
```

### Medir e achar travamento

| Comando | Mostra |
|---|---|
| `go test -bench . -cpuprofile cpu.out` e `go tool pprof -http=: cpu.out` | gráfico de onde o tempo vai |
| `go build -gcflags=-m` | o que vai para o *heap* |
| `kill -QUIT PID` | a pilha de **todas** as goroutines (encerra o programa) |
| `GODEBUG=gctrace=1 ./app` | cada coleta de memória |

| Armadilha | Resultado |
|---|---|
| canal que ninguém lê | goroutine presa para sempre: use `context` com prazo |
| `http.Client{}` sem `Timeout` | espera infinita |
| escrever num `map` nil | *panic*: crie com `make` |
| interface com ponteiro nil dentro | `err != nil` é verdadeiro: devolva `nil` direto |

## Rust

| Comando | Faz |
|---|---|
| `cargo check` | confere sem gerar executável: o mais rápido |
| `cargo clippy -- -D warnings` | sugestões, tratadas como erro |
| `cargo add serde --features derive` | dependência |
| `cargo tree -d` | versões repetidas |
| `cargo test nome -- --nocapture` | um teste, mostrando os prints |
| `cargo run --release -- arg` | otimizado, com argumentos |
| `cargo doc --open` | documentação do projeto e das dependências |
| `cargo fmt` | formata |
| `rustc --explain E0382` | explica o erro, com exemplo |
| `RUST_BACKTRACE=1 cargo run` | a pilha do *panic* |

| O compilador diz | Quer dizer | Saída comum |
|---|---|---|
| `E0382` *borrow of moved value* | o valor mudou de dono | passe `&x`; `clone()` se precisar mesmo de dois |
| `E0502` | lendo e alterando ao mesmo tempo | termine de ler antes; bloco menor |
| `E0597` *does not live long enough* | a referência dura mais que o dono | devolva o valor, não a referência |
| `E0277` *trait bound not satisfied* | falta uma capacidade no tipo | `#[derive(...)]` ou outro tipo |

`dbg!(&x)` mostra arquivo, linha e valor. Troque `unwrap()` por `?` ou
`expect("por que nunca falha")` antes de entregar.

## Pratique

- [ ] Escreva um teste em tabela com três casos
- [ ] Compile um programa Go para ARM e confira com `file`
- [ ] Provoque uma corrida de propósito e veja o `-race` acusar

---

[← Python](04-python.md) · [Manual](../00-indice.md) · [Binário parado →](../reverso/01-binario-parado.md)
