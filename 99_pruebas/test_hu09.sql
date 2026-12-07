-- ============================================================
-- Prueba HU09 - Cancelacion masiva por inasistencia medica
-- Autor: @lady vidal
-- Ejecutar: sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_hu09.sql
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

DECLARE
  vn_medico   NUMBER;
  vd_fecha    DATE;
  vn_total    NUMBER;
  vn_activas  NUMBER;
BEGIN
  -- @lady vidal: buscar un medico con citas activas (PROGRAMADA/CONFIRMADA) en una fecha futura
  SELECT a.ID_MEDICO, TRUNC(c.FECHA_HORA_INICIO)
    INTO vn_medico, vd_fecha
    FROM PROYECTOPLSQL.TBL_CITAS c
    JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a ON a.ID_AGENDA = c.ID_AGENDA
   WHERE c.ID_ESTADO IN (3, 23)
     AND c.FECHA_HORA_INICIO > SYSDATE
     AND ROWNUM = 1
   ORDER BY c.FECHA_HORA_INICIO;

  SELECT COUNT(*)
    INTO vn_activas
    FROM PROYECTOPLSQL.TBL_CITAS c
    JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a ON a.ID_AGENDA = c.ID_AGENDA
   WHERE a.ID_MEDICO = vn_medico
     AND TRUNC(c.FECHA_HORA_INICIO) = vd_fecha
     AND c.ID_ESTADO IN (3, 23);

  DBMS_OUTPUT.PUT_LINE('--- HU09: Cancelacion masiva ---');
  DBMS_OUTPUT.PUT_LINE('Medico=' || vn_medico || ' Fecha=' || TO_CHAR(vd_fecha, 'YYYY-MM-DD'));
  DBMS_OUTPUT.PUT_LINE('Citas activas antes: ' || vn_activas);

  -- @lady vidal: ejecutar la cancelacion masiva (actor ADMIN, unico rol permitido)
  PKG_CITAS.PRO_CANCELAR_CITAS_MEDICO(
    vn_id_medico => vn_medico,
    vd_fecha     => vd_fecha,
    vs_motivo    => 'Prueba HU09 - medico no disponible',
    vs_actor     => 'ADMIN',
    vn_total     => vn_total
  );

  DBMS_OUTPUT.PUT_LINE('Citas canceladas (retorno): ' || vn_total);

  -- @lady vidal: verificar que ya no queden citas activas para ese medico en esa fecha
  SELECT COUNT(*)
    INTO vn_activas
    FROM PROYECTOPLSQL.TBL_CITAS c
    JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a ON a.ID_AGENDA = c.ID_AGENDA
   WHERE a.ID_MEDICO = vn_medico
     AND TRUNC(c.FECHA_HORA_INICIO) = vd_fecha
     AND c.ID_ESTADO IN (3, 23);

  DBMS_OUTPUT.PUT_LINE('Citas activas despues: ' || vn_activas);

  IF vn_activas = 0 AND vn_total > 0 THEN
    DBMS_OUTPUT.PUT_LINE('OK: cancelacion masiva aplicada correctamente.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ERROR: quedaron citas activas o no se cancelo ninguna.');
  END IF;

  -- @lady vidal: un usuario no admin no puede ejecutar la cancelacion masiva
  BEGIN
    PKG_CITAS.PRO_CANCELAR_CITAS_MEDICO(
      vn_id_medico => vn_medico,
      vd_fecha     => vd_fecha,
      vs_motivo    => 'Intento no autorizado',
      vs_actor     => 'RECEPCION',
      vn_total     => vn_total
    );
    DBMS_OUTPUT.PUT_LINE('ERROR: un usuario RECEPCION pudo cancelar masivamente.');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Bloqueo no-admin -> ' || SQLERRM);
  END;

EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No se encontro un medico con citas activas futuras para probar HU09.');
    DBMS_OUTPUT.PUT_LINE('Sugerencia: ejecute datos.sql o reserve una cita primero.');
END;
/

-- @lady vidal: evidencia de citas canceladas por la prueba
SELECT 'CITA ' || c.ID_CITA || ' estado=' || c.ID_ESTADO ||
       ' agenda=' || c.ID_AGENDA ||
       ' inicio=' || TO_CHAR(c.FECHA_HORA_INICIO, 'YYYY-MM-DD HH24:MI') ||
       ' motivo=' || NVL(c.MOTIVO_CANCELACION, '-')
  FROM PROYECTOPLSQL.TBL_CITAS c
 WHERE c.MOTIVO_CANCELACION = 'Prueba HU09 - medico no disponible'
 ORDER BY c.ID_CITA;

-- @lady vidal: evidencia de trazabilidad en LOG_AUDITORIA
SELECT 'LOG ' || ID_LOG || ' actor=' || NVL(USUARIO_ACTOR, '-') ||
       ' accion=' || ACCION ||
       ' tabla=' || TABLA_AFECTADA ||
       ' detalle=' || DETALLES
  FROM PROYECTOPLSQL.LOG_AUDITORIA
 WHERE ACCION = 'CANCELACION_MASIVA'
 ORDER BY ID_LOG DESC
 FETCH FIRST 5 ROWS ONLY;
