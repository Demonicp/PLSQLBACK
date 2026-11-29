-- ============================================================
-- MediCitas - Auditoria generica
-- Convencion: PRO_ / parametros vn_ (number) y vs_ (varchar) en minuscula
-- ============================================================
CREATE OR REPLACE PROCEDURE PROYECTOPLSQL.PRO_REG_AUDITORIA
(
  vn_id_registro IN NUMBER,
  vs_tabla       IN VARCHAR2,
  vs_accion      IN VARCHAR2,
  vs_detalles    IN VARCHAR2,
  vs_operacion   IN VARCHAR2
) AS
  vs_actor   VARCHAR2(100);
  vs_detalle VARCHAR2(4000);
BEGIN
  vs_actor := SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');
  IF vs_actor IS NULL THEN
    vs_actor := USER;
  END IF;

  vs_detalle := 'ID=' || vn_id_registro || ' | ' || vs_operacion || ' | ' || NVL(vs_detalles, 'sin detalle');

  INSERT INTO PROYECTOPLSQL.LOG_AUDITORIA
    (ID_LOG, USUARIO_ACTOR, ACCION, TABLA_AFECTADA, DETALLES, FECHA_HORA)
  VALUES
    (PROYECTOPLSQL.SEQ_LOG.NEXTVAL, vs_actor, vs_accion, vs_tabla, SUBSTR(vs_detalle, 1, 4000), SYSDATE);
END PRO_REG_AUDITORIA;
/
