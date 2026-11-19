-- 900_purge.sql: purga fisica MANUAL de filas con tombstone (IS_DELETED = 'Y').
-- NO forma parte de la instalacion: oracle-install.ps1 no lo ejecuta.
-- Un operador lo ejecuta de forma manual (por ejemplo con SQLcl) conectado como BELENSTAR.
-- Esta operacion es destructiva e irreversible: haga una copia antes de ejecutarla.
--
-- Uso (SQLcl):  define PURGE_DAYS = 90   y luego   @900_purge.sql
-- Debe coincidir con ORACLE_PURGE_DAYS (> 0). Con un valor no numerico o <= 0 no se borra nada.
-- Sentencias separadas por una linea con "/".

DEFINE PURGE_DAYS = 90

-- Tablas hijas sin tombstone propio: se purgan primero, segun los hallazgos que se van a borrar.
DELETE FROM SIGHTING_MEDIA m
 WHERE &&PURGE_DAYS > 0
   AND m.SIGHTING_ID IN (
     SELECT s.SIGHTING_ID
       FROM SIGHTINGS s
      WHERE s.IS_DELETED = 'Y'
        AND s.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY'))
/

DELETE FROM SIGHTINGS s
 WHERE &&PURGE_DAYS > 0
   AND s.IS_DELETED = 'Y'
   AND s.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY')
/

DELETE FROM CASE_MEDIA m
 WHERE &&PURGE_DAYS > 0
   AND m.IS_DELETED = 'Y'
   AND m.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY')
/

DELETE FROM CASE_PUBLISH_RESULTS r
 WHERE &&PURGE_DAYS > 0
   AND r.IS_DELETED = 'Y'
   AND r.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY')
/

DELETE FROM CASE_HISTORY h
 WHERE &&PURGE_DAYS > 0
   AND h.IS_DELETED = 'Y'
   AND h.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY')
/

DELETE FROM CASES c
 WHERE &&PURGE_DAYS > 0
   AND c.IS_DELETED = 'Y'
   AND c.DELETED_AT < SYSTIMESTAMP - NUMTODSINTERVAL(&&PURGE_DAYS, 'DAY')
/

COMMIT
/
