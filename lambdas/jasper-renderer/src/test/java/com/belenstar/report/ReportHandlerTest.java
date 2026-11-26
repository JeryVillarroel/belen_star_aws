package com.belenstar.report;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

import java.util.HashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ReportHandlerTest {
    static ReportService service;

    @BeforeAll
    static void init() {
        System.setProperty("java.awt.headless", "true");
        service = new ReportService();
    }

    private static Map<String, Object> input(Map<String, Object> record) {
        Map<String, Object> in = new HashMap<>();
        in.put("caseId", "case-1");
        in.put("outputKey", "reports/case-1.pdf");
        in.put("qr", "{\"v\":1}");
        in.put("record", record);
        return in;
    }

    @Test
    void writesPdfAndReturnsKey() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        ReportHandler h = new ReportHandler(service, store);
        Map<String, Object> out = h.handleRequest(input(TestData.record("Ñandú", true, false, 2, store)), null);
        assertEquals("reports/case-1.pdf", out.get("reportKey"));
        assertNull(out.get("error"));
        assertTrue(store.objects.get("reports/case-1.pdf").length > 1000);
        assertEquals(0, out.get("warnings"));
    }

    @Test
    void defaultsOutputKeyFromCaseId() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> in = input(TestData.record("X", false, false, 0, store));
        in.remove("outputKey");
        Map<String, Object> out = new ReportHandler(service, store).handleRequest(in, null);
        assertEquals("reports/case-1.pdf", out.get("reportKey"));
    }

    @Test
    void invalidPayloadReturnsStep() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        ReportHandler h = new ReportHandler(service, store);
        assertEquals(ReportHandler.STEP_PAYLOAD, h.handleRequest(new HashMap<>(), null).get("step"));
        assertEquals(ReportHandler.STEP_PAYLOAD, h.handleRequest(null, null).get("step"));
        Map<String, Object> noCase = input(new HashMap<>());
        noCase.remove("caseId");
        assertEquals(ReportHandler.STEP_PAYLOAD, h.handleRequest(noCase, null).get("step"));
        for (String bad : new String[] {"../x.pdf", "reports/../x.pdf", "other/x.pdf", "reports/a/b.pdf", "reports/x.png"}) {
            Map<String, Object> in = input(new HashMap<>());
            in.put("outputKey", bad);
            assertEquals(ReportHandler.STEP_PAYLOAD, h.handleRequest(in, null).get("step"), bad);
        }
        assertTrue(store.objects.isEmpty());
    }

    @Test
    void inaccessibleImagesAreReportedAsWarnings() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> rec = TestData.record("Y", true, false, 1, store);
        store.unreadable.add("cases/main.png");
        Map<String, Object> out = new ReportHandler(service, store).handleRequest(input(rec), null);
        assertEquals("reports/case-1.pdf", out.get("reportKey"));
        assertEquals(1, out.get("warnings"));
    }

    @Test
    void storeFailureReturnsStoreStep() throws Exception {
        TestData.MemoryStore store = new TestData.MemoryStore();
        Map<String, Object> in = input(TestData.record("Z", false, false, 0, store));
        store.failPut = true;
        Map<String, Object> out = new ReportHandler(service, store).handleRequest(in, null);
        assertEquals(ReportHandler.STEP_STORE, out.get("step"));
        assertFalse(out.containsKey("reportKey"));
    }

    @Test
    void renderFailureReturnsRenderStep() {
        TestData.MemoryStore store = new TestData.MemoryStore();
        ReportService broken = new ReportService() {
            @Override
            public Result render(Map<String, Object> record, String qr, String lang, ImageStore s) {
                throw new IllegalStateException("boom");
            }
        };
        Map<String, Object> out = new ReportHandler(broken, store).handleRequest(input(new HashMap<>()), null);
        assertEquals(ReportHandler.STEP_RENDER, out.get("step"));
        assertTrue(store.objects.isEmpty());
    }
}
