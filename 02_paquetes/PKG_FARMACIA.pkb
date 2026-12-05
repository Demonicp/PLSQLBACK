-- ============================================================
-- MediCitas - PKG_FARMACIA (cuerpo) - HU05 / HU06
-- La receta se emite en 29; cada detalle nace en 33.
-- La dispensacion es parcial: lo que no alcanza queda en 34.
-- La receta queda 30 (parcial) o 31 (completa); al anular, 32/36.
-- ============================================================
CREATE OR REPLACE PACKAGE BODY PROYECTOPLSQL.PKG_FARMACIA AS

  ------------------------------------------------------------------
  -- Registro de auditoria de la receta
  ------------------------------------------------------------------
  PROCEDURE PRO_REG_AUD
  (
    vn_id_receta IN NUMBER,
    vs_accion    IN VARCHAR2,
    vs_detalles  IN VARCHAR2,
    vs_operacion IN VARCHAR2
  ) AS
  BEGIN
    PROYECTOPLSQL.PRO_REG_AUDITORIA(
      vn_id_receta,
      'TBL_RECETAS_MEDICAS',
      vs_accion,
      vs_detalles,
      vs_operacion
    );
  END PRO_REG_AUD;

  ------------------------------------------------------------------
  -- HU05: emitir receta
  ------------------------------------------------------------------
  PROCEDURE PRO_EMITIR_RECETA
  (
    vn_id_historia IN  NUMBER,
    vs_items_json  IN  CLOB,
    vn_id_medico   IN  NUMBER DEFAULT NULL,
    vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
    vn_id_receta   OUT NUMBER
  ) AS
    vn_historia NUMBER;
    vn_existente NUMBER;
    vn_items    NUMBER;
    vn_medico   NUMBER;
    vs_nombre   VARCHAR2(150);
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(vs_actor);
    vn_id_receta := NULL;

    SELECT COUNT(*)
      INTO vn_historia
      FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS
     WHERE ID_HISTORIA = vn_id_historia;

    IF vn_historia = 0 THEN
      RAISE_APPLICATION_ERROR(-20040, 'La historia clinica no existe.');
    END IF;

    IF vn_id_medico IS NOT NULL THEN
      SELECT a.ID_MEDICO
        INTO vn_medico
        FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
        JOIN PROYECTOPLSQL.TBL_CITAS c
          ON c.ID_CITA = h.ID_CITA
        JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a
          ON a.ID_AGENDA = c.ID_AGENDA
       WHERE h.ID_HISTORIA = vn_id_historia;

      IF vn_medico <> vn_id_medico THEN
        RAISE_APPLICATION_ERROR(
          -20041,
          'Solo puedes emitir recetas de tus consultas.'
        );
      END IF;
    END IF;

    SELECT COUNT(*)
      INTO vn_existente
      FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
     WHERE ID_HISTORIA = vn_id_historia;

    IF vn_existente > 0 THEN
      RAISE_APPLICATION_ERROR(
        -20042,
        'Esta historia ya tiene una receta asociada.'
      );
    END IF;

    SELECT COUNT(*)
      INTO vn_items
      FROM JSON_TABLE(
        vs_items_json,
        '$[*]'
        COLUMNS (
          medicamento_id NUMBER PATH '$.medicamentoId'
        )
      );

    IF vn_items = 0 THEN
      RAISE_APPLICATION_ERROR(
        -20043,
        'Agrega al menos un medicamento a la receta.'
      );
    END IF;

    FOR r IN (
      SELECT *
        FROM JSON_TABLE(
          vs_items_json,
          '$[*]'
          COLUMNS (
            medicamento_id NUMBER PATH '$.medicamentoId',
            cantidad       NUMBER PATH '$.cantidad',
            indicaciones   VARCHAR2(500) PATH '$.indicaciones'
          )
        )
    ) LOOP
      IF r.medicamento_id IS NULL OR r.cantidad IS NULL OR r.cantidad <= 0 THEN
        RAISE_APPLICATION_ERROR(
          -20044,
          'Las cantidades deben ser mayores a cero.'
        );
      END IF;

      BEGIN
        SELECT NOMBRE
          INTO vs_nombre
          FROM PROYECTOPLSQL.TBL_MEDICAMENTOS
         WHERE ID_MEDICAMENTO = r.medicamento_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(
            -20045,
            'Uno de los medicamentos no existe.'
          );
      END;
    END LOOP;

    INSERT INTO PROYECTOPLSQL.TBL_RECETAS_MEDICAS (
      ID_RECETA,
      ID_HISTORIA,
      ID_ESTADO,
      FECHA_EMISION
    )
    VALUES (
      PROYECTOPLSQL.SEQ_RECETA.NEXTVAL,
      vn_id_historia,
      29,
      SYSDATE
    )
    RETURNING ID_RECETA INTO vn_id_receta;

    FOR r IN (
      SELECT *
        FROM JSON_TABLE(
          vs_items_json,
          '$[*]'
          COLUMNS (
            medicamento_id NUMBER PATH '$.medicamentoId',
            cantidad       NUMBER PATH '$.cantidad',
            indicaciones   VARCHAR2(500) PATH '$.indicaciones'
          )
        )
    ) LOOP
      INSERT INTO PROYECTOPLSQL.TBL_DETALLES_RECETAS (
        ID_DETALLE,
        ID_RECETA,
        ID_MEDICAMENTO,
        ID_FARMACEUTICO,
        ID_ESTADO,
        CANTIDAD,
        CANTIDAD_PENDIENTE,
        DESCRIPCION_USO
      )
      VALUES (
        PROYECTOPLSQL.SEQ_DETALLE.NEXTVAL,
        vn_id_receta,
        r.medicamento_id,
        NULL,
        33,
        r.cantidad,
        r.cantidad,
        NVL(r.indicaciones, 'Segun indicacion medica.')
      );
    END LOOP;

    PRO_REG_AUD(
      vn_id_receta,
      'EMITIR_RECETA',
      'Historia=' || vn_id_historia || ' | Items=' || vn_items,
      'INSERT'
    );

    COMMIT;

  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END PRO_EMITIR_RECETA;

  ------------------------------------------------------------------
  -- HU05: dispensar total o parcialmente
  ------------------------------------------------------------------
  PROCEDURE PRO_DISPENSAR_RECETA
  (
    vn_id_receta       IN NUMBER,
    vn_id_farmaceutico IN NUMBER DEFAULT NULL,
    vs_actor           IN VARCHAR2 DEFAULT 'SISTEMA'
  ) AS
    vn_estado      NUMBER;
    vn_farmaceutico NUMBER;
    vn_entregadas  NUMBER := 0;
    vn_pendientes  NUMBER := 0;
    vn_stock       NUMBER;
    vn_entrega     NUMBER;
    vn_restante    NUMBER;
    vs_nombre      VARCHAR2(150);
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(vs_actor);

    BEGIN
      SELECT ID_ESTADO
        INTO vn_estado
        FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
       WHERE ID_RECETA = vn_id_receta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20047, 'La receta indicada no existe.');
    END;

    IF vn_estado IN (31, 32) THEN
      RAISE_APPLICATION_ERROR(
        -20048,
        'La receta ya fue dispensada o anulada.'
      );
    END IF;

    IF vn_id_farmaceutico IS NOT NULL THEN
      SELECT COUNT(*)
        INTO vn_farmaceutico
        FROM PROYECTOPLSQL.TBL_FARMACEUTICOS
       WHERE ID_FARMACEUTICO = vn_id_farmaceutico;

      IF vn_farmaceutico = 0 THEN
        RAISE_APPLICATION_ERROR(-20051, 'El farmaceutico no existe.');
      END IF;
    END IF;

    FOR r IN (
      SELECT ID_DETALLE, ID_MEDICAMENTO, CANTIDAD_PENDIENTE
        FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
       WHERE ID_RECETA = vn_id_receta
         AND CANTIDAD_PENDIENTE > 0
         FOR UPDATE
    ) LOOP
      BEGIN
        SELECT STOCK_DISPONIBLE, NOMBRE
          INTO vn_stock, vs_nombre
          FROM PROYECTOPLSQL.TBL_MEDICAMENTOS
         WHERE ID_MEDICAMENTO = r.ID_MEDICAMENTO
           FOR UPDATE;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(
            -20045,
            'Uno de los medicamentos no existe.'
          );
      END;

      vn_entrega := LEAST(r.CANTIDAD_PENDIENTE, vn_stock);
      vn_restante := r.CANTIDAD_PENDIENTE - vn_entrega;

      IF vn_entrega > 0 THEN
        UPDATE PROYECTOPLSQL.TBL_MEDICAMENTOS
           SET STOCK_DISPONIBLE = STOCK_DISPONIBLE - vn_entrega
         WHERE ID_MEDICAMENTO = r.ID_MEDICAMENTO;
      END IF;

      UPDATE PROYECTOPLSQL.TBL_DETALLES_RECETAS
         SET CANTIDAD_PENDIENTE = vn_restante,
             ID_ESTADO = CASE WHEN vn_restante = 0 THEN 35 ELSE 34 END,
             ID_FARMACEUTICO = CASE
                                 WHEN vn_entrega > 0
                                   THEN NVL(vn_id_farmaceutico, ID_FARMACEUTICO)
                                 ELSE ID_FARMACEUTICO
                               END
       WHERE ID_DETALLE = r.ID_DETALLE;

      vn_entregadas := vn_entregadas + vn_entrega;
    END LOOP;

    SELECT NVL(SUM(CANTIDAD_PENDIENTE), 0)
      INTO vn_pendientes
      FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
     WHERE ID_RECETA = vn_id_receta;

    UPDATE PROYECTOPLSQL.TBL_RECETAS_MEDICAS
       SET ID_ESTADO = CASE WHEN vn_pendientes = 0 THEN 31 ELSE 30 END
     WHERE ID_RECETA = vn_id_receta;

    PRO_REG_AUD(
      vn_id_receta,
      'DISPENSAR_RECETA',
      'Entregadas=' || vn_entregadas || ' | Pendientes=' || vn_pendientes,
      'UPDATE'
    );

    COMMIT;

  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END PRO_DISPENSAR_RECETA;

  ------------------------------------------------------------------
  -- HU05: anular receta pendiente o parcialmente dispensada
  ------------------------------------------------------------------
  PROCEDURE PRO_ANULAR_RECETA
  (
    vn_id_receta IN NUMBER,
    vs_motivo    IN VARCHAR2 DEFAULT NULL,
    vn_id_medico IN NUMBER DEFAULT NULL,
    vs_actor     IN VARCHAR2 DEFAULT 'SISTEMA'
  ) AS
    vn_estado NUMBER;
    vn_medico NUMBER;
    vn_pend   NUMBER;
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(vs_actor);

    BEGIN
      SELECT ID_ESTADO
        INTO vn_estado
        FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
       WHERE ID_RECETA = vn_id_receta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20052, 'La receta indicada no existe.');
    END;

    IF vn_estado IN (31, 32) THEN
      RAISE_APPLICATION_ERROR(
        -20053,
        'La receta ya fue dispensada o anulada.'
      );
    END IF;

    IF vn_id_medico IS NOT NULL THEN
      SELECT a.ID_MEDICO
        INTO vn_medico
        FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS r
        JOIN PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
          ON h.ID_HISTORIA = r.ID_HISTORIA
        JOIN PROYECTOPLSQL.TBL_CITAS c
          ON c.ID_CITA = h.ID_CITA
        JOIN PROYECTOPLSQL.TBL_AGENDAS_MEDICOS a
          ON a.ID_AGENDA = c.ID_AGENDA
       WHERE r.ID_RECETA = vn_id_receta;

      IF vn_medico <> vn_id_medico THEN
        RAISE_APPLICATION_ERROR(
          -20054,
          'Solo puedes anular tus propias recetas.'
        );
      END IF;
    END IF;

    UPDATE PROYECTOPLSQL.TBL_DETALLES_RECETAS
       SET ID_ESTADO = 36,
           CANTIDAD_PENDIENTE = 0
     WHERE ID_RECETA = vn_id_receta
       AND CANTIDAD_PENDIENTE > 0;

    SELECT COUNT(*)
      INTO vn_pend
      FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
     WHERE ID_RECETA = vn_id_receta
       AND ID_ESTADO = 36;

    UPDATE PROYECTOPLSQL.TBL_RECETAS_MEDICAS
       SET ID_ESTADO = 32
     WHERE ID_RECETA = vn_id_receta;

    PRO_REG_AUD(
      vn_id_receta,
      'ANULAR_RECETA',
      'Motivo=' || NVL(vs_motivo, 'No indicado') ||
      ' | Anulados=' || vn_pend,
      'UPDATE'
    );

    COMMIT;

  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END PRO_ANULAR_RECETA;

END PKG_FARMACIA;
/
