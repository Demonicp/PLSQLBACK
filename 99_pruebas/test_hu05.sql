-- ============================================================
-- Prueba HU05 / HU06 - Receta parcial, completa y anulacion
-- Requiere que test_hu03 haya creado una historia adicional.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

DECLARE
  vn_historia      NUMBER;
  vn_historia2     NUMBER;
  vn_receta        NUMBER;
  vn_receta2       NUMBER;
  vn_estado        NUMBER;
  vn_pendientes    NUMBER;
  vn_stock_antes   NUMBER;
  vn_stock_despues NUMBER;
  vn_detalle       NUMBER;
  vn_log           NUMBER;
  vn_med           NUMBER := 2; -- Ibuprofeno: 18 unidades, minimo 30
  vs_json          CLOB;
BEGIN
  SELECT MIN(h.ID_HISTORIA)
    INTO vn_historia
    FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
    LEFT JOIN PROYECTOPLSQL.TBL_RECETAS_MEDICAS r
      ON r.ID_HISTORIA = h.ID_HISTORIA
   WHERE r.ID_RECETA IS NULL;

  IF vn_historia IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('HU05: no hay historia sin receta para probar.');
    RETURN;
  END IF;

  vs_json := '[{"medicamentoId":1,"cantidad":5,"indicaciones":"Prueba HU05"},' ||
             '{"medicamentoId":2,"cantidad":20,"indicaciones":"Prueba HU05 parcial"}]';

  SELECT STOCK_DISPONIBLE
    INTO vn_stock_antes
    FROM PROYECTOPLSQL.TBL_MEDICAMENTOS
   WHERE ID_MEDICAMENTO = vn_med;

  PKG_FARMACIA.PRO_EMITIR_RECETA(
    vn_id_historia => vn_historia,
    vs_items_json  => vs_json,
    vn_id_medico   => NULL,
    vs_actor       => 'test_hu05',
    vn_id_receta   => vn_receta
  );

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta;

  IF vn_estado <> 29 THEN
    RAISE_APPLICATION_ERROR(-20100, 'La receta no quedo Emitida.');
  END IF;

  PKG_FARMACIA.PRO_DISPENSAR_RECETA(vn_receta, 1, 'test_hu05');

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta;

  IF vn_estado <> 30 THEN
    RAISE_APPLICATION_ERROR(-20108, 'La receta no quedo parcial (30).');
  END IF;

  SELECT ID_DETALLE, ID_ESTADO, CANTIDAD_PENDIENTE
    INTO vn_detalle, vn_estado, vn_pendientes
    FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
   WHERE ID_RECETA = vn_receta
     AND ID_MEDICAMENTO = vn_med;

  IF vn_estado <> 34 OR vn_pendientes <> 2 THEN
    RAISE_APPLICATION_ERROR(-20101, 'El detalle no quedo parcial con 2 pendientes.');
  END IF;

  SELECT STOCK_DISPONIBLE
    INTO vn_stock_despues
    FROM PROYECTOPLSQL.TBL_MEDICAMENTOS
   WHERE ID_MEDICAMENTO = vn_med;

  IF vn_stock_despues <> 0 THEN
    RAISE_APPLICATION_ERROR(-20102, 'El stock debio quedar en 0.');
  END IF;

  SELECT COUNT(*)
    INTO vn_log
    FROM PROYECTOPLSQL.LOG_AUDITORIA
   WHERE TABLA_AFECTADA = 'TBL_MEDICAMENTOS'
     AND ACCION = 'STOCK_AGOTADO'
     AND DETALLES LIKE 'ID=' || vn_med || ' |%';

  IF vn_log = 0 THEN
    RAISE_APPLICATION_ERROR(-20103, 'HU06 no registro STOCK_AGOTADO.');
  END IF;

  -- Segundo intento sin stock: debe seguir parcial, sin error.
  PKG_FARMACIA.PRO_DISPENSAR_RECETA(vn_receta, 1, 'test_hu05');

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta;

  IF vn_estado <> 30 THEN
    RAISE_APPLICATION_ERROR(-20104, 'La receta debio seguir parcial.');
  END IF;

  -- Llega stock y se completa la receta.
  UPDATE PROYECTOPLSQL.TBL_MEDICAMENTOS
     SET STOCK_DISPONIBLE = 10
   WHERE ID_MEDICAMENTO = vn_med;

  PKG_FARMACIA.PRO_DISPENSAR_RECETA(vn_receta, 1, 'test_hu05');

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta;

  SELECT CANTIDAD_PENDIENTE
    INTO vn_pendientes
    FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
   WHERE ID_RECETA = vn_receta
     AND ID_MEDICAMENTO = vn_med;

  SELECT STOCK_DISPONIBLE
    INTO vn_stock_despues
    FROM PROYECTOPLSQL.TBL_MEDICAMENTOS
   WHERE ID_MEDICAMENTO = vn_med;

  IF vn_estado <> 31 OR vn_pendientes <> 0 OR vn_stock_despues <> 8 THEN
    RAISE_APPLICATION_ERROR(-20105, 'La receta no quedo completa con stock 8.');
  END IF;

  DBMS_OUTPUT.PUT_LINE(
    'HU05 OK: receta=' || vn_receta ||
    ' parcial->completa | stock ' || vn_stock_antes || '->8'
  );

  -- Segunda historia libre: anular una receta parcial.
  SELECT MIN(h.ID_HISTORIA)
    INTO vn_historia2
    FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS h
    LEFT JOIN PROYECTOPLSQL.TBL_RECETAS_MEDICAS r
      ON r.ID_HISTORIA = h.ID_HISTORIA
   WHERE r.ID_RECETA IS NULL;

  IF vn_historia2 IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('HU05: sin segunda historia libre; se omite anulacion.');
    RETURN;
  END IF;

  PKG_FARMACIA.PRO_EMITIR_RECETA(
    vn_id_historia => vn_historia2,
    vs_items_json  => vs_json,
    vn_id_medico   => NULL,
    vs_actor       => 'test_hu05',
    vn_id_receta   => vn_receta2
  );

  PKG_FARMACIA.PRO_DISPENSAR_RECETA(vn_receta2, 1, 'test_hu05');

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta2;

  IF vn_estado <> 30 THEN
    RAISE_APPLICATION_ERROR(-20106, 'La receta a anular no quedo parcial.');
  END IF;

  PKG_FARMACIA.PRO_ANULAR_RECETA(vn_receta2, 'Prueba HU05', NULL, 'test_hu05');

  SELECT ID_ESTADO
    INTO vn_estado
    FROM PROYECTOPLSQL.TBL_RECETAS_MEDICAS
   WHERE ID_RECETA = vn_receta2;

  SELECT COUNT(*)
    INTO vn_pendientes
    FROM PROYECTOPLSQL.TBL_DETALLES_RECETAS
   WHERE ID_RECETA = vn_receta2
     AND ID_ESTADO = 36;

  IF vn_estado <> 32 OR vn_pendientes <> 1 THEN
    RAISE_APPLICATION_ERROR(-20107, 'La anulacion no dejo receta 32 y detalle 36.');
  END IF;

  DBMS_OUTPUT.PUT_LINE('HU05 OK: receta=' || vn_receta2 || ' anulada (32/36)');

  BEGIN
    PKG_FARMACIA.PRO_ANULAR_RECETA(vn_receta, 'Duplicada', NULL, 'test_hu05');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio anular una receta dispensada.');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Anulacion bloqueada -> ' || SQLERRM);
  END;

EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('HU05 ERROR: ' || SQLERRM);
    RAISE;
END;
/
