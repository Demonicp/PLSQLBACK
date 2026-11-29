-- ============================================================
-- MediCitas - PKG_CITAS (especificacion) - HU01 / HU02
-- Agenda por bloques con citas de 90 minutos (1 h 30 min)
-- ============================================================
CREATE OR REPLACE PACKAGE PROYECTOPLSQL.PKG_CITAS AS
  C_DURACION_MINUTOS CONSTANT NUMBER := 90;
  EXC_MEDICO_OCUPADO EXCEPTION;

  -- Devuelve 'S' si el bloque tiene al menos un cupo de 3 horas libre
  FUNCTION FN_AGENDA_TIENE_CUPO(vn_id_agenda IN NUMBER) RETURN CHAR;

  PROCEDURE PRO_RESERVAR_CITA
  (
    vn_id_paciente IN  NUMBER,
    vn_id_agenda   IN  NUMBER,
    vs_inicio      IN  VARCHAR2,
    vs_motivo      IN  VARCHAR2 DEFAULT NULL,
    vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
    vn_id_cita     OUT NUMBER
  );

  PROCEDURE PRO_CANCELAR_CITA
  (
    vn_id_cita IN NUMBER,
    vs_motivo  IN VARCHAR2 DEFAULT NULL,
    vs_actor   IN VARCHAR2 DEFAULT 'SISTEMA'
  );
END PKG_CITAS;
/
