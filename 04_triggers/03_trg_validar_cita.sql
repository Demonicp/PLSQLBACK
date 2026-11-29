-- ============================================================
-- MediCitas - Validacion de estado de cita (estilo TRG_VALIDAR_SALARIO)
-- ============================================================
CREATE OR REPLACE TRIGGER PROYECTOPLSQL.TRG_VALIDAR_CITA
BEFORE UPDATE ON PROYECTOPLSQL.TBL_CITAS
FOR EACH ROW
BEGIN
  IF :NEW.ID_ESTADO = 5 AND :OLD.ID_ESTADO = 5 THEN
    RAISE_APPLICATION_ERROR(-20013, 'La cita ya esta cancelada.');
  ELSIF :NEW.ID_ESTADO = 5 AND :OLD.ID_ESTADO = 4 THEN
    RAISE_APPLICATION_ERROR(-20013, 'No se puede cancelar una cita ya atendida.');
  END IF;
END;
/
