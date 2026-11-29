-- ============================================================
-- Prueba HU01 / HU02
-- Bloque de atencion 07:00-12:00, citas de 1 h 30 min
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

DECLARE
  vn_agenda  NUMBER;
  vs_inicio  VARCHAR2(30);
  vs_inicio2 VARCHAR2(30);
  vs_inicio3 VARCHAR2(30);
  vs_desal   VARCHAR2(30);
  vn_cita1   NUMBER;
  vn_cita2   NUMBER;
  vn_cita3   NUMBER;
  vn_dummy   NUMBER;
BEGIN
  -- Bloque futuro del medico 1 sin citas activas
  SELECT ID_AGENDA, TO_CHAR(FECHA_HORA_INICIO, 'YYYY-MM-DD HH24:MI:SS')
    INTO vn_agenda, vs_inicio
    FROM (
      SELECT a.ID_AGENDA, a.FECHA_HORA_INICIO
        FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a
       WHERE a.ID_MEDICO = 1
         AND a.ID_ESTADO = 60
         AND a.FECHA_HORA_INICIO > SYSDATE
         AND NOT EXISTS (
               SELECT 1 FROM PROYECTOPLSQL.TBL_CITAS c
                WHERE c.ID_AGENDA = a.ID_AGENDA AND c.ID_ESTADO IN (3, 23))
       ORDER BY a.FECHA_HORA_INICIO
    ) WHERE ROWNUM = 1;

  vs_inicio2 := TO_CHAR(TO_DATE(vs_inicio, 'YYYY-MM-DD HH24:MI:SS') + PKG_CITAS.C_DURACION_MINUTOS / 1440,
                        'YYYY-MM-DD HH24:MI:SS');
  vs_inicio3 := TO_CHAR(TO_DATE(vs_inicio, 'YYYY-MM-DD HH24:MI:SS') + 2 * PKG_CITAS.C_DURACION_MINUTOS / 1440,
                        'YYYY-MM-DD HH24:MI:SS');
  vs_desal   := TO_CHAR(TO_DATE(vs_inicio, 'YYYY-MM-DD HH24:MI:SS') + 30 / 1440,
                        'YYYY-MM-DD HH24:MI:SS');

  DBMS_OUTPUT.PUT_LINE('Bloque ' || vn_agenda || ' | atencion desde ' || vs_inicio);

  PKG_CITAS.PRO_RESERVAR_CITA(1, vn_agenda, vs_inicio, 'Prueba 1', 'TEST', vn_cita1);
  PKG_CITAS.PRO_RESERVAR_CITA(2, vn_agenda, vs_inicio2, 'Prueba 2', 'TEST', vn_cita2);
  PKG_CITAS.PRO_RESERVAR_CITA(3, vn_agenda, vs_inicio3, 'Prueba 3', 'TEST', vn_cita3);
  DBMS_OUTPUT.PUT_LINE('Citas creadas: ' || vn_cita1 || ', ' || vn_cita2 || ', ' || vn_cita3);

  BEGIN
    PKG_CITAS.PRO_RESERVAR_CITA(4, vn_agenda, vs_inicio, 'Cuarta', 'TEST', vn_dummy);
    DBMS_OUTPUT.PUT_LINE('ERROR: la cuarta reserva no fue bloqueada');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Cuarta bloqueada -> ' || SQLERRM);
  END;

  BEGIN
    PKG_CITAS.PRO_RESERVAR_CITA(5, vn_agenda, vs_desal, 'Desalineada', 'TEST', vn_dummy);
    DBMS_OUTPUT.PUT_LINE('ERROR: acepto una hora desalineada');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Hora desalineada bloqueada -> ' || SQLERRM);
  END;

  PKG_CITAS.PRO_CANCELAR_CITA(vn_cita1, 'Cancelada en prueba', 'TEST');
  DBMS_OUTPUT.PUT_LINE('Cita cancelada: ' || vn_cita1);
END;
/

SELECT 'BLOQUE ' || a.ID_AGENDA || ' estado=' || a.ID_ESTADO ||
       ' atencion ' || TO_CHAR(a.FECHA_HORA_INICIO, 'HH24:MI') || '-' ||
       TO_CHAR(a.FECHA_HORA_FIN, 'HH24:MI')
  FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a
 WHERE a.ID_AGENDA = (SELECT c.ID_AGENDA FROM PROYECTOPLSQL.TBL_CITAS c
                       WHERE c.MOTIVO = 'Prueba 2' AND ROWNUM = 1);

SELECT 'CITA ' || ID_CITA || ' estado=' || ID_ESTADO || ' ' ||
       TO_CHAR(FECHA_HORA_INICIO, 'HH24:MI') || '-' ||
       TO_CHAR(FECHA_HORA_FIN, 'HH24:MI') || ' motivo=' || NVL(MOTIVO_CANCELACION, '-')
  FROM PROYECTOPLSQL.TBL_CITAS
 WHERE MOTIVO IN ('Prueba 1', 'Prueba 2', 'Prueba 3')
 ORDER BY ID_CITA;
