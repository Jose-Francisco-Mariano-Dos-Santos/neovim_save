// Script do Ghidra (modo headless): descompila o programa inteiro para um arquivo C.
// Chamado por lua/custom/reverso/descompilar.lua:
//   analyzeHeadless <pasta> <projeto> -import <binário> -scriptPath <esta pasta> -postScript ExportarC.java <saida.c>
import ghidra.app.script.GhidraScript;
import ghidra.app.util.exporter.CppExporter;
import java.io.File;

public class ExportarC extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 1) {
            printerr("ExportarC: falta o arquivo de saída");
            return;
        }
        File out = new File(args[0]);
        CppExporter exporter = new CppExporter();
        if (!exporter.export(out, currentProgram, null, monitor)) {
            printerr("ExportarC: a exportação falhou");
        }
    }
}
