-- 004_reader_grants.sql: privilegios de solo lectura para BELENSTAR_READER.
-- Se ejecuta conectado como BELENSTAR (propietario de las vistas). Idempotente.
-- El usuario BELENSTAR_READER lo crea oracle-install.ps1 antes de ejecutar este script.
-- SELECT solo sobre las vistas enmascaradas VR_*; nunca sobre tablas ni sobre vistas V_*.
-- Sentencias separadas por una linea con "/".

GRANT SELECT ON VR_CASES_ACTIVE TO BELENSTAR_READER
/

GRANT SELECT ON VR_CASE_SIGHTINGS TO BELENSTAR_READER
/

GRANT SELECT ON VR_CASE_SUMMARY TO BELENSTAR_READER
/

GRANT SELECT ON VR_CASE_TIMELINE TO BELENSTAR_READER
/

GRANT SELECT ON VR_SYNC_STATUS TO BELENSTAR_READER
/
