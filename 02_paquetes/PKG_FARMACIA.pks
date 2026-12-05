-- ============================================================
-- MediCitas - PKG_FARMACIA (especificacion) - HU05 / HU06
-- Emision, dispensacion parcial/completa y anulacion de recetas.
-- ============================================================
CREATE OR REPLACE PACKAGE PROYECTOPLSQL.PKG_FARMACIA AS

  PROCEDURE PRO_EMITIR_RECETA
  (
    vn_id_historia IN  NUMBER,
    vs_items_json  IN  CLOB,
    vn_id_medico   IN  NUMBER DEFAULT NULL,
    vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
    vn_id_receta   OUT NUMBER
  );

  PROCEDURE PRO_DISPENSAR_RECETA
  (
    vn_id_receta       IN NUMBER,
    vn_id_farmaceutico IN NUMBER DEFAULT NULL,
    vs_actor           IN VARCHAR2 DEFAULT 'SISTEMA'
  );

  PROCEDURE PRO_ANULAR_RECETA
  (
    vn_id_receta IN NUMBER,
    vs_motivo    IN VARCHAR2 DEFAULT NULL,
    vn_id_medico IN NUMBER DEFAULT NULL,
    vs_actor     IN VARCHAR2 DEFAULT 'SISTEMA'
  );

END PKG_FARMACIA;
/
