package com.belenstar.report;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;

import java.io.IOException;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * Entrada: { caseId, outputKey?, qr?, lang?, record } (ver design/report-contract.md).
 * Salida correcta: { reportKey, pages, warnings }.
 * Salida con error: { error, step, message } (nunca lanza, igual que la invocación interna del poster).
 */
public class ReportHandler implements RequestHandler<Map<String, Object>, Map<String, Object>> {
    static final String STEP_PAYLOAD = "report_payload_invalid";
    static final String STEP_RENDER = "report_generation_failed";
    static final String STEP_STORE = "report_store_failed";
    private static final Pattern OUTPUT_KEY = Pattern.compile("^reports/[A-Za-z0-9._-]+\\.pdf$");

    private ReportService service;
    private ImageStore store;

    /** Constructor de Lambda: usa S3 con el bucket de MEDIA_BUCKET. */
    public ReportHandler() {
        this.service = new ReportService();
        String bucket = System.getenv("MEDIA_BUCKET");
        this.store = bucket == null || bucket.isEmpty() ? null : new S3ImageStore(bucket);
    }

    /** Constructor para pruebas. */
    ReportHandler(ReportService service, ImageStore store) {
        this.service = service;
        this.store = store;
    }

    @Override
    @SuppressWarnings("unchecked")
    public Map<String, Object> handleRequest(Map<String, Object> input, Context context) {
        if (input == null || !(input.get("record") instanceof Map)) {
            return error(STEP_PAYLOAD, "Falta el objeto record");
        }
        Object caseId = input.get("caseId");
        if (!(caseId instanceof String) || ((String) caseId).isEmpty()) {
            return error(STEP_PAYLOAD, "Falta caseId");
        }
        String outputKey = input.get("outputKey") instanceof String ? (String) input.get("outputKey") : "reports/" + caseId + ".pdf";
        if (!OUTPUT_KEY.matcher(outputKey).matches()) {
            return error(STEP_PAYLOAD, "outputKey no permitida");
        }
        if (store == null) {
            return error(STEP_STORE, "MEDIA_BUCKET no configurado");
        }
        String qr = input.get("qr") instanceof String ? (String) input.get("qr") : null;

        ReportService.Result result;
        try {
            Map<String, Object> rec = (Map<String, Object>) input.get("record");
            Object lang = input.get("lang") != null ? input.get("lang") : rec.get("lang");
            result = service.render(rec, qr, lang instanceof String ? (String) lang : null, store);
        } catch (Exception e) {
            System.err.println("render falló: " + e.getClass().getName());
            return error(STEP_RENDER, "No se pudo generar el PDF del reporte");
        }
        try {
            store.put(outputKey, result.pdf, "application/pdf");
        } catch (IOException e) {
            System.err.println("store falló: " + e.getClass().getName());
            return error(STEP_STORE, "No se pudo guardar el reporte");
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("reportKey", outputKey);
        out.put("pages", result.pages);
        out.put("warnings", result.warnings);
        return out;
    }

    private static Map<String, Object> error(String step, String message) {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("error", message);
        out.put("step", step);
        out.put("message", message);
        return out;
    }
}
