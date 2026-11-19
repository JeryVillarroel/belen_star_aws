package com.belenstar.report;

import net.sf.jasperreports.engine.JasperCompileManager;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;
import java.util.stream.Collectors;
import java.util.stream.Stream;

/** Compila las plantillas .jrxml a .jasper durante el build (args: carpeta origen, carpeta destino). */
public final class ReportCompiler {
    private ReportCompiler() { }

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("Uso: ReportCompiler <carpeta jrxml> <carpeta destino>");
        }
        Path src = Paths.get(args[0]);
        Path dest = Paths.get(args[1]);
        Files.createDirectories(dest);
        List<Path> templates;
        try (Stream<Path> s = Files.list(src)) {
            templates = s.filter(p -> p.toString().endsWith(".jrxml")).sorted().collect(Collectors.toList());
        } catch (IOException e) {
            throw new IllegalStateException("No se pudo leer " + src, e);
        }
        if (templates.isEmpty()) {
            throw new IllegalStateException("No hay plantillas .jrxml en " + src);
        }
        for (Path t : templates) {
            String name = t.getFileName().toString().replaceAll("\\.jrxml$", ".jasper");
            File out = dest.resolve(name).toFile();
            JasperCompileManager.compileReportToFile(t.toString(), out.getPath());
            System.out.println("Plantilla compilada: " + out);
        }
    }
}
