-- ============================================================
-- Prueba HU03 - Registro de consulta medica
-- Toma una cita Programada/Confirmada sin historia y registra la consulta.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

DECLARE
  vn_cita     NUMBER;
  vn_historia NUMBER;
  vn_estado   NUMBER;
BEGIN
  SELECT MIN(c.ID_CITA)
    INTO vn_cita
    FROM PROYECTOPLSQL.TBL_CITAS c
   WHERE c.ID_ESTADO IN (3, 23)
     AND NOT EXISTS (
           SELECT 1 FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
            WHERE h.ID_CITA = c.ID_CITA
         );

  IF vn_cita IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('HU03: no hay citas Programadas/Confirmadas sin historia para probar.');
    RETURN;
  END IF;

  PKG_HISTORIA.PRO_REGISTRAR_CONSULTA(
    vn_id_cita     => vn_cita,
    vs_diagnostico => 'Infeccion respiratoria aguda',
    vs_notas       => 'Paciente presenta tos y malestar general. Se realiza valoracion medica.'
  );

  SELECT COUNT(*), MAX(c.ID_ESTADO)
    INTO vn_historia, vn_estado
    FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
    JOIN PROYECTOPLSQL.TBL_CITAS c ON c.ID_CITA = h.ID_CITA
   WHERE h.ID_CITA = vn_cita;

  DBMS_OUTPUT.PUT_LINE('HU03 OK: cita=' || vn_cita ||
                       ' historias=' || vn_historia ||
                       ' estado_cita=' || vn_estado);

  -- Una cita ya atendida no se puede volver a registrar
  BEGIN
    PKG_HISTORIA.PRO_REGISTRAR_CONSULTA(vn_cita, 'Duplicada', NULL);
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio registrar dos veces la misma cita.');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Segunda ejecucion bloqueada -> ' || SQLERRM);
  END;
END;
/
