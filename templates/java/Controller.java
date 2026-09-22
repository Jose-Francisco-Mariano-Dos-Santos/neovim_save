package {{_ask:Pacote_}};

import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/{{_ask:Rota (ex: produtos)_}}")
public class {{_file_name_}} {

    @GetMapping
    public List<Object> listar() {
        {{_cursor_}}return List.of();
    }

    @GetMapping("/{id}")
    public Object buscar(@PathVariable Long id) {
        return null;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Object criar(@RequestBody Object body) {
        return body;
    }

    @PutMapping("/{id}")
    public Object atualizar(@PathVariable Long id, @RequestBody Object body) {
        return body;
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void remover(@PathVariable Long id) {
    }
}
