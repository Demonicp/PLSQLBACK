SET SERVEROUTPUT ON;

BEGIN

    PROYECTOPLSQL.PKG_HISTORIA.PRO_REGISTRAR_CONSULTA(
        vn_id_cita     => 421,
        vs_diagnostico => 'Infeccion respiratoria aguda',
        vs_notas       => 'Paciente presenta tos y malestar general. Se realiza valoracion medica.'
    );

    DBMS_OUTPUT.PUT_LINE('HU03 ejecutada correctamente.');

END;
/


SELECT *
FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS
WHERE ID_CITA = 421;

SELECT
    ID_CITA,
    ID_ESTADO
FROM PROYECTOPLSQL.TBL_CITAS
WHERE ID_CITA = 421;