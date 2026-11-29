-- ============================================================
-- MediCitas - PKG_CITAS (cuerpo) - HU01 / HU02
-- Agenda = bloque; cada cita ocupa 90 minutos (1 h 30 min) dentro del bloque.
-- ============================================================
CREATE OR REPLACE PACKAGE BODY PROYECTOPLSQL.PKG_CITAS AS

  ------------------------------------------------------------------
  -- HU01: cupo disponible en el bloque (respeta citas activas)
  ------------------------------------------------------------------
  FUNCTION FN_AGENDA_TIENE_CUPO (vn_id_agenda IN NUMBER) RETURN CHAR AS
    vn_bloque_ini DATE;
    vn_bloque_fin DATE;
    vn_cupo       DATE;
    vn_ocupado    NUMBER;
  BEGIN
    SELECT FECHA_HORA_INICIO, FECHA_HORA_FIN
      INTO vn_bloque_ini, vn_bloque_fin
      FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
     WHERE ID_AGENDA = vn_id_agenda;

    vn_cupo := vn_bloque_ini;
    WHILE vn_cupo + C_DURACION_MINUTOS / 1440 <= vn_bloque_fin LOOP
      SELECT COUNT(*)
        INTO vn_ocupado
        FROM PROYECTOPLSQL.TBL_CITAS
       WHERE ID_AGENDA = vn_id_agenda
         AND ID_ESTADO IN (3, 23)
         AND vn_cupo < FECHA_HORA_FIN
         AND vn_cupo + C_DURACION_MINUTOS / 1440 > FECHA_HORA_INICIO;

      IF vn_ocupado = 0 THEN
        RETURN 'S';
      END IF;

      vn_cupo := vn_cupo + C_DURACION_MINUTOS / 1440;
    END LOOP;

    RETURN 'N';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'N';
  END FN_AGENDA_TIENE_CUPO;

  ------------------------------------------------------------------
  -- HU01: Reserva de cita sin solapamiento
  ------------------------------------------------------------------
  PROCEDURE PRO_RESERVAR_CITA
  (
    vn_id_paciente IN  NUMBER,
    vn_id_agenda   IN  NUMBER,
    vs_inicio      IN  VARCHAR2,
    vs_motivo      IN  VARCHAR2 DEFAULT NULL,
    vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
    vn_id_cita     OUT NUMBER
  ) AS
    vn_medico     NUMBER;
    vn_bloque_ini DATE;
    vn_bloque_fin DATE;
    vn_estado     NUMBER;
    vn_inicio     DATE;
    vn_fin        DATE;
    vn_dummy      NUMBER;
    vn_solapes    NUMBER;
    vn_nuevo      NUMBER;
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(vs_actor);
    vn_id_cita := NULL;

    BEGIN
      SELECT ID_MEDICO INTO vn_medico
        FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
       WHERE ID_AGENDA = vn_id_agenda;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20011, 'La agenda indicada no existe.');
    END;

    BEGIN
      vn_inicio := TO_DATE(vs_inicio, 'YYYY-MM-DD HH24:MI:SS');
    EXCEPTION
      WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20015, 'La hora enviada no es valida.');
    END;

    -- Serializar todas las agendas del medico para esa fecha
    FOR r IN (SELECT ID_AGENDA
                FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
               WHERE ID_MEDICO = vn_medico
                 AND TRUNC(FECHA_HORA_INICIO) = TRUNC(vn_inicio)
               ORDER BY ID_AGENDA) LOOP
      SELECT ID_ESTADO INTO vn_dummy
        FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
       WHERE ID_AGENDA = r.ID_AGENDA
         FOR UPDATE;
    END LOOP;

    SELECT ID_ESTADO, FECHA_HORA_INICIO, FECHA_HORA_FIN
      INTO vn_estado, vn_bloque_ini, vn_bloque_fin
      FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
     WHERE ID_AGENDA = vn_id_agenda;

    vn_fin := vn_inicio + C_DURACION_MINUTOS / 1440;

    IF TRUNC(vn_bloque_ini) <> TRUNC(vn_inicio) THEN
      RAISE_APPLICATION_ERROR(-20015, 'La hora no pertenece a la fecha del bloque.');
    END IF;

    IF vn_estado IN (62, 63) OR vn_bloque_fin < SYSDATE THEN
      RAISE EXC_MEDICO_OCUPADO;
    END IF;

    IF vn_inicio < vn_bloque_ini OR vn_fin > vn_bloque_fin THEN
      RAISE_APPLICATION_ERROR(-20015, 'La hora elegida no cabe dentro del bloque.');
    END IF;

    IF MOD(ROUND((vn_inicio - vn_bloque_ini) * 1440), C_DURACION_MINUTOS) <> 0 THEN
      RAISE_APPLICATION_ERROR(-20015, 'La hora debe iniciar en un cupo de 1 hora y media.');
    END IF;

    -- Sin cupos libres en el bloque
    IF FN_AGENDA_TIENE_CUPO(vn_id_agenda) = 'N' THEN
      RAISE EXC_MEDICO_OCUPADO;
    END IF;

    BEGIN
      SELECT ID_PACIENTE INTO vn_dummy
        FROM PROYECTOPLSQL.TBL_PACIENTES
       WHERE ID_PACIENTE = vn_id_paciente;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20014, 'El paciente indicado no existe.');
    END;

    -- Solapamiento con citas activas del medico ese dia (cualquier bloque)
    SELECT COUNT(*)
      INTO vn_solapes
      FROM PROYECTOPLSQL.TBL_CITAS c
      JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a ON a.ID_AGENDA = c.ID_AGENDA
     WHERE a.ID_MEDICO = vn_medico
       AND TRUNC(a.FECHA_HORA_INICIO) = TRUNC(vn_inicio)
       AND c.ID_ESTADO IN (3, 23)
       AND vn_inicio < c.FECHA_HORA_FIN
       AND vn_fin > c.FECHA_HORA_INICIO;

    IF vn_solapes > 0 THEN
      RAISE_APPLICATION_ERROR(-20016, 'El medico ya tiene una cita en ese horario.');
    END IF;

    INSERT INTO PROYECTOPLSQL.TBL_CITAS
      (ID_CITA, ID_PACIENTE, ID_AGENDA, ID_ESTADO, FECHA_REGISTRO,
       FECHA_HORA_INICIO, FECHA_HORA_FIN, MOTIVO)
    VALUES
      (PROYECTOPLSQL.SEQ_CITA.NEXTVAL, vn_id_paciente, vn_id_agenda, 3, SYSDATE,
       vn_inicio, vn_fin, vs_motivo)
    RETURNING ID_CITA INTO vn_id_cita;

    -- Recalcular estado del bloque
    IF FN_AGENDA_TIENE_CUPO(vn_id_agenda) = 'S' THEN
      vn_nuevo := 60;
    ELSE
      vn_nuevo := 61;
    END IF;

    UPDATE PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
       SET ID_ESTADO = vn_nuevo
     WHERE ID_AGENDA = vn_id_agenda;

    COMMIT;
  EXCEPTION
    WHEN EXC_MEDICO_OCUPADO THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20010, 'EXC_MEDICO_OCUPADO: el horario ya no esta disponible.');
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END PRO_RESERVAR_CITA;

  ------------------------------------------------------------------
  -- HU02: Cancelacion de cita y liberacion del cupo
  ------------------------------------------------------------------
  PROCEDURE PRO_CANCELAR_CITA
  (
    vn_id_cita IN NUMBER,
    vs_motivo  IN VARCHAR2 DEFAULT NULL,
    vs_actor   IN VARCHAR2 DEFAULT 'SISTEMA'
  ) AS
    vn_estado     NUMBER;
    vn_agenda     NUMBER;
    vn_bloque_fin DATE;
    vn_nuevo      NUMBER;
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(vs_actor);

    BEGIN
      SELECT ID_ESTADO, ID_AGENDA
        INTO vn_estado, vn_agenda
        FROM PROYECTOPLSQL.TBL_CITAS
       WHERE ID_CITA = vn_id_cita
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012, 'La cita indicada no existe.');
    END;

    IF vn_estado = 5 THEN
      RAISE_APPLICATION_ERROR(-20013, 'La cita ya esta cancelada.');
    ELSIF vn_estado = 4 THEN
      RAISE_APPLICATION_ERROR(-20013, 'No se puede cancelar una cita ya atendida.');
    END IF;

    UPDATE PROYECTOPLSQL.TBL_CITAS
       SET ID_ESTADO = 5,
           MOTIVO_CANCELACION = vs_motivo
     WHERE ID_CITA = vn_id_cita;

    SELECT FECHA_HORA_FIN INTO vn_bloque_fin
      FROM PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
     WHERE ID_AGENDA = vn_agenda;

    IF vn_bloque_fin < SYSDATE THEN
      vn_nuevo := 63;
    ELSIF FN_AGENDA_TIENE_CUPO(vn_agenda) = 'S' THEN
      vn_nuevo := 60;
    ELSE
      vn_nuevo := 61;
    END IF;

    UPDATE PROYECTOPLSQL.TBL_AGENDAS_MEDICOS
       SET ID_ESTADO = vn_nuevo
     WHERE ID_AGENDA = vn_agenda;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END PRO_CANCELAR_CITA;

END PKG_CITAS;
/
