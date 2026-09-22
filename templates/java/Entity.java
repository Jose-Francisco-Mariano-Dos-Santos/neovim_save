package {{_ask:Pacote_}};

import jakarta.persistence.*;

@Entity
@Table(name = "{{_ask:Tabela_}}")
public class {{_file_name_}} {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    {{_cursor_}}

    public Long getId() {
        return id;
    }
}
