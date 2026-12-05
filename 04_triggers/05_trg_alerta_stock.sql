-- ============================================================
-- MediCitas - HU06: alerta de stock minimo
-- Cada salida de inventario que deje el medicamento en o por
-- debajo del minimo registra STOCK_BAJO / STOCK_AGOTADO.
-- ============================================================
CREATE OR REPLACE TRIGGER PROYECTOPLSQL.TRG_ALERTA_STOCK
AFTER UPDATE OF STOCK_DISPONIBLE ON PROYECTOPLSQL.TBL_MEDICAMENTOS
FOR EACH ROW
WHEN (NEW.STOCK_DISPONIBLE <= NEW.STOCK_MINIMO)
DECLARE
  v_accion  VARCHAR2(30);
  v_detalle VARCHAR2(500);
BEGIN
  IF :NEW.STOCK_DISPONIBLE <= 0 THEN
    v_accion := 'STOCK_AGOTADO';
  ELSE
    v_accion := 'STOCK_BAJO';
  END IF;

  v_detalle := 'Medicamento=' || :NEW.NOMBRE ||
               ' | Stock ' || :OLD.STOCK_DISPONIBLE || '->' || :NEW.STOCK_DISPONIBLE ||
               ' | Minimo=' || :NEW.STOCK_MINIMO;

  PROYECTOPLSQL.PRO_REG_AUDITORIA(
    :NEW.ID_MEDICAMENTO,
    'TBL_MEDICAMENTOS',
    v_accion,
    v_detalle,
    'UPDATE'
  );
END;
/
