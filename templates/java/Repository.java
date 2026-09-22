package {{_ask:Pacote_}};

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface {{_file_name_}} extends JpaRepository<{{_ask:Entidade_}}, Long> {
    {{_cursor_}}
}
