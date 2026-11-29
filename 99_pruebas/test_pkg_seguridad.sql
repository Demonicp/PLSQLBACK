-- ============================================================
-- Prueba PKG_SEGURIDAD
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE ON
SET VERIFY OFF

ACCEPT clave CHAR PROMPT 'Clave demo de los usuarios (no se versiona): ' HIDE

DECLARE
  vs_usuario VARCHAR2(50);

  PROCEDURE probar(vs_u IN VARCHAR2, vs_p IN VARCHAR2) IS
    vn_i NUMBER;
    vs_r VARCHAR2(20);
    vn_e NUMBER;
    vs_n VARCHAR2(200);
  BEGIN
    PKG_SEGURIDAD.PRO_INICIAR_SESION(vs_u, vs_p, vn_i, vs_r, vn_e, vs_n);
    DBMS_OUTPUT.PUT_LINE('OK  ' || RPAD(vs_u, 18) || ' rol=' || RPAD(vs_r, 14) ||
                         ' entidad=' || NVL(TO_CHAR(vn_e), 'null') || ' nombre=' || vs_n);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('ERR ' || RPAD(vs_u, 18) || ' -> ' || SQLERRM);
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- LOGIN CORRECTOS ---');
  probar('dr.jhon.cano', '&clave');
  probar('ADMIN', '&clave');
  probar('FARMACEUTICO01', '&clave');

  SELECT USUARIO INTO vs_usuario FROM PROYECTOPLSQL.TBL_USUARIOS WHERE ID_USUARIO = 1;
  probar(vs_usuario, '&clave');

  DBMS_OUTPUT.PUT_LINE('--- CLAVE INCORRECTA (AUDITOR x4) ---');
  probar('AUDITOR', 'mala');
  probar('AUDITOR', 'mala');
  probar('AUDITOR', 'mala');
  probar('AUDITOR', 'mala');
END;
/

BEGIN
  UPDATE PROYECTOPLSQL.TBL_USUARIOS
     SET ID_ESTADO = 1, INTENTOS_FALLIDOS = 0
   WHERE USUARIO = 'AUDITOR';
  COMMIT;
END;
/

SELECT 'AUDITOR estado=' || ID_ESTADO || ' intentos=' || INTENTOS_FALLIDOS
  FROM PROYECTOPLSQL.TBL_USUARIOS WHERE USUARIO = 'AUDITOR';
