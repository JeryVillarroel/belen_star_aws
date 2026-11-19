package com.belenstar.report;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.Map;

/** Utilidades de imágenes. {@link #stream} se invoca desde las expresiones de las plantillas. */
public final class ImageUtil {
    private ImageUtil() { }

    /** Devuelve la imagen asociada a la clave, o null si no existe (el elemento queda en blanco). */
    public static InputStream stream(Map<String, byte[]> images, String key) {
        if (images == null || key == null || key.isEmpty()) {
            return null;
        }
        byte[] data = images.get(key);
        return data == null ? null : new ByteArrayInputStream(data);
    }

    /**
     * Reduce la imagen para que su lado mayor no pase de maxSide y la recodifica como JPEG.
     * Lanza IOException si los bytes no son una imagen legible.
     */
    public static byte[] resizeToJpeg(byte[] data, int maxSide) throws IOException {
        BufferedImage src = ImageIO.read(new ByteArrayInputStream(data));
        if (src == null) {
            throw new IOException("Formato de imagen no soportado");
        }
        int w = src.getWidth();
        int h = src.getHeight();
        double scale = Math.min(1.0, (double) maxSide / Math.max(w, h));
        int nw = Math.max(1, (int) Math.round(w * scale));
        int nh = Math.max(1, (int) Math.round(h * scale));
        BufferedImage out = new BufferedImage(nw, nh, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = out.createGraphics();
        try {
            g.setColor(Color.WHITE);
            g.fillRect(0, 0, nw, nh);
            g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR);
            g.drawImage(src, 0, 0, nw, nh, null);
        } finally {
            g.dispose();
        }
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        if (!ImageIO.write(out, "jpg", bos)) {
            throw new IOException("No se pudo codificar la imagen");
        }
        return bos.toByteArray();
    }
}
