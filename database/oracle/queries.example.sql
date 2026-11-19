-- queries.example.sql: consultas de ejemplo sobre las vistas del respaldo.
-- Solo lectura. Ejecutelas conectado como BELENSTAR (vistas V_*).
-- BELENSTAR_READER debe usar las vistas VR_* (mismas columnas, con telefono y correo
-- enmascarados) calificadas con el propietario del esquema, por ejemplo <propietario>.VR_CASES_ACTIVE.
-- No forma parte de la instalacion. Sentencias separadas por una linea con "/".

-- 1. Casos por estado
SELECT STATUS, COUNT(*) AS TOTAL
  FROM V_CASES_ACTIVE
 GROUP BY STATUS
 ORDER BY TOTAL DESC
/

-- 2. Casos creados en un rango de fechas (ajuste las fechas)
SELECT CASE_ID, STATUS, PERSON_FULL_NAME, CREATED_AT
  FROM V_CASES_ACTIVE
 WHERE CREATED_AT >= TIMESTAMP '2026-01-01 00:00:00 +00:00'
   AND CREATED_AT <  TIMESTAMP '2026-02-01 00:00:00 +00:00'
 ORDER BY CREATED_AT
/

-- 3. Hallazgos probables (LIKELY_MATCH = 'Y'), los mas recientes primero
SELECT CASE_ID, SIGHTING_ID, PERSON_FULL_NAME, MATCH_SCORE, MATCH_THRESHOLD, SEEN_AT, LOC_ADDRESS
  FROM V_CASE_SIGHTINGS
 WHERE LIKELY_MATCH = 'Y'
 ORDER BY CREATED_AT DESC
/

-- 4. Casos sin hallazgos
SELECT CASE_ID, STATUS, PERSON_FULL_NAME, CREATED_AT
  FROM V_CASE_SUMMARY
 WHERE SIGHTINGS_COUNT = 0
 ORDER BY CREATED_AT
/

-- 5. Casos eliminados en DynamoDB (tombstone); consulta la tabla porque las vistas los excluyen
SELECT CASE_ID, STATUS, PERSON_FULL_NAME, DELETED_AT
  FROM CASES
 WHERE IS_DELETED = 'Y'
 ORDER BY DELETED_AT DESC
/

-- 6. Casos con hallazgos probables y su ultimo hallazgo
SELECT CASE_ID, PERSON_FULL_NAME, SIGHTINGS_COUNT, LIKELY_MATCH_COUNT, LAST_SIGHTING_AT
  FROM V_CASE_SUMMARY
 WHERE LIKELY_MATCH_COUNT > 0
 ORDER BY LAST_SIGHTING_AT DESC
/

-- 7. Linea de tiempo de un caso (reemplace el identificador)
SELECT TS, EVENT_TYPE, TO_STATUS, NOTE
  FROM V_CASE_TIMELINE
 WHERE CASE_ID = 'REEMPLACE-CASE-ID'
 ORDER BY TS
/

-- 8. Estado de la sincronizacion
SELECT ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, PENDING_ERRORS
  FROM V_SYNC_STATUS
 ORDER BY ENTITY
/
