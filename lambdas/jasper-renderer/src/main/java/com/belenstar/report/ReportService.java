package com.belenstar.report;

import com.fasterxml.jackson.databind.ObjectMapper;
import net.sf.jasperreports.engine.JRException;
import net.sf.jasperreports.engine.JRParameter;
import net.sf.jasperreports.engine.JasperExportManager;
import net.sf.jasperreports.engine.JasperFillManager;
import net.sf.jasperreports.engine.JasperPrint;
import net.sf.jasperreports.engine.JasperReport;
import net.sf.jasperreports.engine.data.JsonDataSource;
import net.sf.jasperreports.engine.util.JRLoader;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.ResourceBundle;
import java.util.Set;

/** Arma los datos y renderiza el PDF (ficha del caso + detalle de avistamientos). */
public class ReportService {
    static final String QR_KEY = "__qr__";
    static final int MAIN_PHOTO_MAX_SIDE = 900;
    static final int THUMB_MAX_SIDE = 400;
    static final int MAX_THUMBS = 4;

    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final JasperReport ficha;
    private final JasperReport avistamientos;

    public ReportService() {
        this.ficha = load("/reports/ficha_caso.jasper");
        this.avistamientos = load("/reports/avistamientos.jasper");
    }

    /** Resultado del renderizado. */
    public static final class Result {
        public final byte[] pdf;
        public final int pages;
        public final int warnings;

        Result(byte[] pdf, int pages, int warnings) {
            this.pdf = pdf;
            this.pages = pages;
            this.warnings = warnings;
        }
    }

    private static JasperReport load(String resource) {
        try (InputStream in = ReportService.class.getResourceAsStream(resource)) {
            if (in == null) {
                throw new IllegalStateException("Plantilla compilada no encontrada: " + resource);
            }
            return (JasperReport) JRLoader.loadObject(in);
        } catch (IOException | JRException e) {
            throw new IllegalStateException("No se pudo cargar la plantilla " + resource, e);
        }
    }

    /**
     * @param record  datos planos de la ficha; incluye la lista "sightings" (ver design/report-contract.md)
     * @param qr      contenido del QR (puede ser null o vacío)
     * @param store   origen de las imágenes
     */
    public Result render(Map<String, Object> input, String qr, ImageStore store) throws JRException, IOException {
        return render(input, qr, null, store);
    }

    /** Idiomas soportados para las etiquetas del PDF; el predeterminado es es. */
    static final String DEFAULT_LANG = "es";
    static final String BUNDLE = "ReportLabels";

    /** Devuelve "en" para en / en-XX (sin distinguir mayúsculas) y "es" para cualquier otro valor. */
    static String resolveLang(Object raw) {
        if (raw instanceof String) {
            String l = ((String) raw).trim().toLowerCase(Locale.ROOT);
            if (l.equals("en") || l.startsWith("en-") || l.startsWith("en_")) {
                return "en";
            }
        }
        return DEFAULT_LANG;
    }

    /**
     * @param lang    idioma de las etiquetas ("es" o "en"); null, vacío o no soportado equivale a "es"
     */
    public Result render(Map<String, Object> input, String qr, String lang, ImageStore store) throws JRException, IOException {
        String language = resolveLang(lang);
        Locale locale = "en".equals(language) ? Locale.US : new Locale("es", "GT");
        ResourceBundle bundle = ResourceBundle.getBundle(BUNDLE, new Locale(language), ReportService.class.getClassLoader(),
            ResourceBundle.Control.getNoFallbackControl(ResourceBundle.Control.FORMAT_PROPERTIES));
        Map<String, Object> record = normalize(input);
        int[] warnings = {0};
        Map<String, byte[]> images = new HashMap<>();

        loadImage(images, store, str(record.get("photoKey")), MAIN_PHOTO_MAX_SIDE, warnings);
        for (Map<String, Object> s : sightings(record)) {
            for (int i = 1; i <= MAX_THUMBS; i++) {
                loadImage(images, store, str(s.get("thumb" + i)), THUMB_MAX_SIDE, warnings);
            }
        }
        if (qr != null && !qr.isEmpty()) {
            images.put(QR_KEY, QrUtil.png(qr, 300));
        }

        Map<String, Object> params = new HashMap<>();
        params.put("IMAGES", images);
        params.put("SUBREPORT", avistamientos);
        params.put(JRParameter.REPORT_LOCALE, locale);
        params.put(JRParameter.REPORT_RESOURCE_BUNDLE, bundle);

        byte[] json = MAPPER.writeValueAsBytes(Collections.singletonMap("records", Collections.singletonList(record)));
        JsonDataSource ds = new JsonDataSource(new ByteArrayInputStream(json), "records");
        JasperPrint print = JasperFillManager.fillReport(ficha, params, ds);
        byte[] pdf = JasperExportManager.exportReportToPdf(print);
        return new Result(pdf, print.getPages().size(), warnings[0]);
    }

    static final String[] RECORD_FIELDS = {
        "caseId", "caseShort", "statusText", "fullName", "nicknames", "ageText", "gender", "heightText", "physicalText",
        "marks", "lastSeenText", "address", "clothing", "circumstances", "urgentMedication", "medicalText", "legalText",
        "complainantText", "contact", "photoKey", "sightingsCount", "generatedAtText"};
    static final String[] SIGHTING_FIELDS = {
        "number", "seenAtText", "reportedAtText", "address", "coordsText", "description", "matchText", "likelyMatch",
        "reporterName", "reporterEmail", "reporterPhone", "mediaNote", "thumb1", "thumb2", "thumb3", "thumb4"};

    /** Copia el registro con todos los campos de texto presentes (cadena vacía si faltan) para que las plantillas no reciban null. */
    static Map<String, Object> normalize(Map<String, Object> input) {
        Map<String, Object> out = new HashMap<>(input);
        for (String f : RECORD_FIELDS) {
            out.put(f, input.get(f) == null ? "" : String.valueOf(input.get(f)));
        }
        List<Map<String, Object>> list = new ArrayList<>();
        for (Map<String, Object> s : sightings(input)) {
            Map<String, Object> n = new HashMap<>(s);
            for (String f : SIGHTING_FIELDS) {
                n.put(f, s.get(f) == null ? "" : String.valueOf(s.get(f)));
            }
            list.add(n);
        }
        out.put("sightings", list);
        return out;
    }

    private static void loadImage(Map<String, byte[]> images, ImageStore store, String key, int maxSide, int[] warnings) {
        if (key == null || key.isEmpty() || images.containsKey(key)) {
            return;
        }
        try {
            images.put(key, ImageUtil.resizeToJpeg(store.get(key), maxSide));
        } catch (IOException | RuntimeException e) {
            // Una imagen que falta no impide generar el PDF: el recuadro queda en blanco.
            warnings[0]++;
        }
    }

    @SuppressWarnings("unchecked")
    static List<Map<String, Object>> sightings(Map<String, Object> record) {
        Object v = record.get("sightings");
        if (!(v instanceof List)) {
            return Collections.emptyList();
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (Object o : (List<Object>) v) {
            if (o instanceof Map) {
                out.add((Map<String, Object>) o);
            }
        }
        return out;
    }

    /** Todas las claves de imagen que usará el reporte (útil para pruebas). */
    static Set<String> imageKeys(Map<String, Object> record) {
        Set<String> keys = new LinkedHashSet<>();
        String main = str(record.get("photoKey"));
        if (main != null && !main.isEmpty()) {
            keys.add(main);
        }
        for (Map<String, Object> s : sightings(record)) {
            for (int i = 1; i <= MAX_THUMBS; i++) {
                String k = str(s.get("thumb" + i));
                if (k != null && !k.isEmpty()) {
                    keys.add(k);
                }
            }
        }
        return keys;
    }

    static String str(Object o) {
        return o == null ? null : String.valueOf(o);
    }
}
