package com.belenstar.report;

import java.io.IOException;

/** Acceso a objetos de S3 (se reemplaza en las pruebas). */
public interface ImageStore {
    byte[] get(String key) throws IOException;

    void put(String key, byte[] data, String contentType) throws IOException;
}
