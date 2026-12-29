# Python

[← Manual](../00-indice.md) · Guia: [Projetos](../../guias/02-projetos.md)

> [!NOTE]
> No editor, **ruff** formata e aponta erros e **ty** confere os tipos. Aqui: ambientes,
> depuração, testes e como achar o que está lento.

## Ambiente: um por projeto

| Com `uv` (rápido) | Sem instalar nada | Faz |
|---|---|---|
| `uv init app` | | projeto novo |
| `uv venv` | `python3 -m venv .venv` | cria o ambiente |
| `uv add requests` | `.venv/bin/pip install requests` | instala (o `uv` anota no `pyproject.toml`) |
| `uv sync` | `.venv/bin/pip install -r requirements.txt` | instala o que o projeto pede |
| `uv run app.py` | `.venv/bin/python app.py` | roda com o ambiente certo |
| `uvx ferramenta` | `pipx run ferramenta` | roda um programa sem instalar |

> [!WARNING]
> `externally-managed-environment` é o Debian protegendo o Python do sistema. A saída é
> um ambiente (`.venv`), não `--break-system-packages`.

## ruff

| Comando | Faz |
|---|---|
| `ruff check --fix` | corrige o que é seguro |
| `ruff format` | formata |
| `ruff rule F841` | explica uma regra |
| `# noqa: F841` | ignora nesta linha |

```toml
# pyproject.toml
[tool.ruff]
line-length = 100
[tool.ruff.lint]
select = ["E", "F", "I", "B", "UP", "S"]   # I ordena imports, B acha bugs, S segurança
```

## Depurar

| Jeito | Quando |
|---|---|
| `print(f"{total=}")` | escreve `total=42`, com o nome |
| `breakpoint()` | abre o `pdb` naquela linha |
| `python -m pdb -c continue app.py` | para onde a exceção acontecer |
| `python -X dev app.py` | mostra avisos escondidos, como arquivo não fechado |
| `python -i app.py` | termina e deixa você explorar as variáveis |

| No `pdb` | Faz |
|---|---|
| `n` / `s` / `c` / `r` | próxima / entra / continua / até retornar |
| `p x` · `pp x` | mostra · formatado |
| `w` · `u` · `d` | pilha · sobe · desce |
| `b 42, i == 7` | breakpoint com condição |
| `interact` | console completo com as variáveis dali |

## pytest

| Comando | Faz |
|---|---|
| `pytest -x` | para no primeiro erro |
| `pytest --lf` | só os que falharam |
| `pytest -k 'login and not lento'` | por nome |
| `pytest -s` | mostra os `print` |
| `pytest --pdb` | abre o depurador na falha |
| `pytest --durations=5` | os 5 mais lentos |

```python
import pytest

@pytest.mark.parametrize("texto, esperado", [("", 0), ("a b", 2), ("  a  ", 1)])
def test_conta_palavras(texto, esperado):
    assert conta(texto) == esperado

def test_grava(tmp_path):               # pasta temporária, apagada depois
    arq = tmp_path / "a.txt"
    grava(arq)
    assert arq.read_text() == "ok"
```

## Lento?

| Comando | Mostra |
|---|---|
| `python -m timeit -s 'x=range(1000)' 'sum(x)'` | tempo de um trecho |
| `python -m cProfile -s cumtime app.py \| head -30` | tempo por função |
| `py-spy top --pid PID` | um programa já rodando, sem parar |
| `python -X importtime app.py` | o que atrasa a abertura |

## Armadilhas

| Código | Problema | Escreva |
|---|---|---|
| `def f(x, lista=[])` | a mesma lista em todas as chamadas | `lista=None` e crie dentro |
| `except:` | esconde até o `Ctrl+C` | `except ValueError:` |
| `x is 1000` | compara identidade | `x == 1000` |
| `open(a).read()` | arquivo aberto | `with open(a) as f:` |
| `lambda: i` num laço | todas veem o último `i` | `lambda i=i: i` |
| arquivo seu chamado `random.py` | esconde o da biblioteca | outro nome |

## Pratique

- [ ] Crie um projeto com ambiente próprio e instale um pacote nele
- [ ] Pare com `breakpoint()` e use `interact`
- [ ] Escreva um teste com três casos usando `parametrize`

---

[← Desempenho](03-desempenho.md) · [Manual](../00-indice.md) · [Go e Rust →](05-go-e-rust.md)
