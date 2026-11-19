package com.belenstar.report;

import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.text.PDFTextStripper;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ReportServiceTest {
    static ReportService service;
    static final String QR = "{\"v\":1,\"caseId\":\"3f2a9c1e\",\"name\":\"Prueba\"}";

    @BeforeAll
    static void init() {
        System.setProperty("java.awt.headless", "true");
        service = new ReportService();
    }

    static String text(byte[] pdf) throws Exception {
        try (PDDocument doc = PDDocument.load(pdf)) {
            return new PDFTextStripper().getText(doc);
        }
    }

    static void save(String name, byte[] pdf) throws Exception {
        Path dir = Paths.get("target");
        Files.createDirectories(dir);
        Files.write(dir.resolve(name), pdf);
    }

    @Test
    void generatesValidPdfWithSpanishText() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Ñandú Álvarez Güell, José", true, false, 1, store);
        ReportService.Result r = service.render(rec, QR, store);
        assertEquals("%PDF", new String(r.pdf, 0, 4, StandardCharsets.US_ASCII));
        save("test.pdf", r.pdf);
        String t = text(r.pdf);
        assertTrue(t.contains("Ñandú Álvarez Güell, José"), "nombre con tildes y ñ: " + t);
        assertTrue(t.contains("PERSONA DESAPARECIDA"));
        assertTrue(t.contains("Vestimenta"));
        assertTrue(t.contains("Avistamiento 1"));
        assertTrue(t.contains("José Pérez Ñuñez"));
        assertEquals(0, r.warnings);
        assertTrue(r.pages >= 2);
    }

    @Test
    void urgentMedicationAlertAppearsOnlyWhenNeeded() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        String with = text(service.render(TestData.record("Ana", true, true, 0, store), QR, store).pdf);
        String without = text(service.render(TestData.record("Ana", true, false, 0, store), QR, store).pdf);
        assertTrue(with.contains("REQUIERE MEDICACIÓN URGENTE"));
        assertTrue(with.contains("insulina"));
        assertTrue(!without.contains("REQUIERE MEDICACIÓN URGENTE"));
    }

    @Test
    void caseWithoutPhotoAddressOrOptionalData() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Sin Foto", false, false, 0, store);
        rec.remove("address");
        rec.remove("circumstances");
        rec.remove("nicknames");
        rec.remove("contact");
        ReportService.Result r = service.render(rec, null, store);
        save("test-sin-foto.pdf", r.pdf);
        String t = text(r.pdf);
        assertTrue(t.contains("Sin Foto"));
        assertTrue(t.contains("Sin fotografía"));
        assertEquals(0, r.warnings);
    }

    @Test
    void zeroSightingsShowsEmptyMessage() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        ReportService.Result r = service.render(TestData.record("Cero", true, false, 0, store), QR, store);
        assertTrue(text(r.pdf).contains("Sin avistamientos reportados"));
        assertEquals(2, r.pages);
    }

    @Test
    void twentySightingsPaginateAndRenderQuickly() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Veinte", true, true, 20, store);
        long t0 = System.nanoTime();
        ReportService.Result r = service.render(rec, QR, store);
        long ms = (System.nanoTime() - t0) / 1_000_000;
        save("test-20.pdf", r.pdf);
        System.out.println("20 avistamientos: " + r.pages + " páginas, " + ms + " ms, " + r.pdf.length + " bytes");
        String t = text(r.pdf);
        assertTrue(t.contains("Avistamiento 1 ") && t.contains("Avistamiento 20 "));
        assertTrue(r.pages >= 6, "páginas: " + r.pages);
        assertTrue(ms < 20_000, "tiempo: " + ms);
        assertTrue(r.pdf.length < 5_000_000);
    }

    @Test
    void missingImagesAreCountedAsWarningsAndDoNotAbort() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Con Fallos", true, false, 2, store);
        store.objects.remove("cases/main.png");
        store.unreadable.add("sightings/1/1.png");
        ReportService.Result r = service.render(rec, QR, store);
        assertEquals("%PDF", new String(r.pdf, 0, 4, StandardCharsets.US_ASCII));
        assertEquals(2, r.warnings);
    }

    @Test
    void notAnImageIsIgnored() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Corrupta", true, false, 0, store);
        store.objects.put("cases/main.png", "no es una imagen".getBytes(StandardCharsets.UTF_8));
        ReportService.Result r = service.render(rec, QR, store);
        assertEquals(1, r.warnings);
    }
}
