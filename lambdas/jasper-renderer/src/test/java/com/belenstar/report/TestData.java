package com.belenstar.report;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Datos de ejemplo y un ImageStore en memoria para las pruebas. */
final class TestData {
    private TestData() { }

    static final class MemoryStore implements ImageStore {
        final Map<String, byte[]> objects = new HashMap<>();
        final Set<String> unreadable = new HashSet<>();
        boolean failPut;

        @Override
        public byte[] get(String key) throws IOException {
            if (unreadable.contains(key) || !objects.containsKey(key)) {
                throw new IOException("NoSuchKey " + key);
            }
            return objects.get(key);
        }

        @Override
        public void put(String key, byte[] data, String contentType) throws IOException {
            if (failPut) {
                throw new IOException("put failed");
            }
            objects.put(key, data);
        }
    }

    static byte[] png(int w, int h, Color color) throws IOException {
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setColor(color);
        g.fillRect(0, 0, w, h);
        g.setColor(Color.WHITE);
        g.fillOval(w / 4, h / 8, w / 2, h / 2);
        g.dispose();
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        ImageIO.write(img, "png", bos);
        return bos.toByteArray();
    }

    static Map<String, Object> record(String name, boolean withPhoto, boolean urgent, int sightings, MemoryStore store) throws IOException {
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("caseId", "3f2a9c1e-0000-4000-8000-000000000001");
        r.put("caseShort", "3f2a9c1e");
        r.put("statusText", "Activo");
        r.put("fullName", name);
        r.put("nicknames", "Nandi");
        r.put("ageText", "34 años");
        r.put("gender", "Masculino");
        r.put("heightText", "172 cm");
        r.put("physicalText", "Complexión delgada · Cabello negro · Piel morena");
        r.put("marks", "Cicatriz en la ceja derecha, tatuaje de ancla en el antebrazo izquierdo");
        r.put("lastSeenText", "12 de noviembre de 2026, 18:30");
        r.put("address", "6a avenida 12-34, zona 1, Ciudad de Guatemala");
        r.put("clothing", "Camisa azul, pantalón de mezclilla y zapatos negros");
        r.put("circumstances", "Salió del trabajo y no regresó a casa.");
        r.put("urgentMedication", String.valueOf(urgent));
        r.put("medicalText", urgent ? "Medicación: insulina cada 8 horas. Condición: diabetes tipo 1." : "");
        r.put("legalText", "Denuncia presentada · N.º 2026-001234");
        r.put("complainantText", "María Álvarez · +50255512345 · maria@example.com");
        r.put("contact", "911");
        r.put("sightingsCount", String.valueOf(sightings));
        r.put("generatedAtText", "19/11/2026 10:00");
        if (withPhoto) {
            r.put("photoKey", "cases/main.png");
            store.objects.put("cases/main.png", png(600, 800, new Color(70, 110, 160)));
        }
        List<Map<String, Object>> list = new ArrayList<>();
        for (int i = 1; i <= sightings; i++) {
            list.add(sighting(i, store));
        }
        r.put("sightings", list);
        return r;
    }

    static Map<String, Object> sighting(int n, MemoryStore store) throws IOException {
        Map<String, Object> s = new LinkedHashMap<>();
        s.put("number", String.valueOf(n));
        s.put("seenAtText", "1" + (n % 9) + " de noviembre de 2026, 09:15");
        s.put("reportedAtText", "1" + (n % 9) + "/11/2026 10:00");
        s.put("address", n % 2 == 0 ? "" : "Mercado Central, zona 1");
        s.put("coordsText", "14.6349, -90.5069");
        s.put("description", "Vi a una persona parecida cerca del mercado, llevaba una camisa azul. Estaba sola y parecía desorientada. " + "Más detalle. ".repeat(n % 5 * 4));
        s.put("matchText", (60 + n) + " %");
        s.put("likelyMatch", String.valueOf(n % 3 == 0));
        s.put("reporterName", n % 4 == 0 ? "No disponible" : "José Pérez Ñuñez");
        s.put("reporterEmail", "reportero" + n + "@example.com");
        s.put("reporterPhone", "+5025551" + (1000 + n));
        s.put("mediaNote", n % 5 == 0 ? "1 video adjunto (no incluido en el PDF)" : "");
        for (int i = 1; i <= 2 + n % 3; i++) {
            String key = "sightings/" + n + "/" + i + ".png";
            s.put("thumb" + i, key);
            store.objects.put(key, png(640, 480, new Color(40 * i, 120, 90)));
        }
        return s;
    }
}
