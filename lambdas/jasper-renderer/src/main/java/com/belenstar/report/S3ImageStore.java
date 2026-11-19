package com.belenstar.report;

import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.http.urlconnection.UrlConnectionHttpClient;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;

import java.io.IOException;

/** Implementación de {@link ImageStore} sobre un bucket de S3. */
public class S3ImageStore implements ImageStore {
    private final S3Client s3;
    private final String bucket;

    public S3ImageStore(String bucket) {
        this(S3Client.builder().httpClientBuilder(UrlConnectionHttpClient.builder()).build(), bucket);
    }

    S3ImageStore(S3Client s3, String bucket) {
        this.s3 = s3;
        this.bucket = bucket;
    }

    @Override
    public byte[] get(String key) throws IOException {
        try {
            return s3.getObjectAsBytes(GetObjectRequest.builder().bucket(bucket).key(key).build()).asByteArray();
        } catch (RuntimeException e) {
            throw new IOException("No se pudo leer s3://" + bucket + "/" + key + ": " + e.getClass().getSimpleName(), e);
        }
    }

    @Override
    public void put(String key, byte[] data, String contentType) throws IOException {
        try {
            s3.putObject(PutObjectRequest.builder().bucket(bucket).key(key).contentType(contentType).build(),
                    RequestBody.fromBytes(data));
        } catch (RuntimeException e) {
            throw new IOException("No se pudo escribir s3://" + bucket + "/" + key + ": " + e.getClass().getSimpleName(), e);
        }
    }
}
