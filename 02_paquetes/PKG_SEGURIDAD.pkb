-- ============================================================
-- MediCitas - PKG_SEGURIDAD (cuerpo)
-- ============================================================
CREATE OR REPLACE PACKAGE BODY PROYECTOPLSQL.PKG_SEGURIDAD AS

  ------------------------------------------------------------------
  -- Registro interno en LOG_AUDITORIA
  ------------------------------------------------------------------
  PROCEDURE PRO_REG_LOG
  (
    vs_actor    IN VARCHAR2,
    vs_accion   IN VARCHAR2,
    vs_detalles IN VARCHAR2
  ) AS
  BEGIN
    INSERT INTO PROYECTOPLSQL.LOG_AUDITORIA
      (ID_LOG, USUARIO_ACTOR, ACCION, TABLA_AFECTADA, DETALLES, FECHA_HORA)
    VALUES
      (PROYECTOPLSQL.SEQ_LOG.NEXTVAL, SUBSTR(NVL(vs_actor, 'SISTEMA'), 1, 100),
       vs_accion, 'TBL_USUARIOS', SUBSTR(vs_detalles, 1, 4000), SYSDATE);
  END PRO_REG_LOG;

  ------------------------------------------------------------------
  -- Inicio de sesion por roles
  ------------------------------------------------------------------
  PROCEDURE PRO_INICIAR_SESION
  (
    vs_usuario    IN  VARCHAR2,
    vs_contrasena IN  VARCHAR2,
    vn_id_usuario OUT NUMBER,
    vs_rol        OUT VARCHAR2,
    vn_id_entidad OUT NUMBER,
    vs_nombre     OUT VARCHAR2
  ) AS
    vn_estado  NUMBER;
    vn_tipo    NUMBER;
    vs_hash    VARCHAR2(200);
    vs_hash_ingresado VARCHAR2(200);
    vs_actor   VARCHAR2(100);
  BEGIN
    vn_id_usuario := NULL;
    vn_id_entidad := NULL;
    vs_rol        := NULL;
    vs_nombre     := NULL;
    vs_actor      := SUBSTR(vs_usuario, 1, 100);

    BEGIN
      SELECT ID_USUARIO, ID_ESTADO, ID_TIPO_ENTIDAD, CONTRASENA
        INTO vn_id_usuario, vn_estado, vn_tipo, vs_hash
        FROM PROYECTOPLSQL.TBL_USUARIOS
       WHERE UPPER(USUARIO) = UPPER(TRIM(vs_usuario));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        PRO_REG_LOG(vs_actor, 'LOGIN_FALLIDO', 'Usuario no registrado');
        COMMIT;
        RAISE_APPLICATION_ERROR(-20001, 'Credenciales invalidas.');
    END;

    IF vn_estado = 22 THEN
      PRO_REG_LOG(vs_actor, 'LOGIN_FALLIDO', 'Usuario bloqueado');
      COMMIT;
      RAISE_APPLICATION_ERROR(-20002, 'Usuario bloqueado. Contacte al administrador.');
    ELSIF vn_estado = 2 THEN
      PRO_REG_LOG(vs_actor, 'LOGIN_FALLIDO', 'Usuario inactivo');
      COMMIT;
      RAISE_APPLICATION_ERROR(-20003, 'Usuario inactivo. Contacte al administrador.');
    END IF;

    SELECT RAWTOHEX(STANDARD_HASH(vs_contrasena, 'SHA256'))
      INTO vs_hash_ingresado
      FROM DUAL;

    IF vs_hash_ingresado IS NULL OR vs_hash <> vs_hash_ingresado THEN
      UPDATE PROYECTOPLSQL.TBL_USUARIOS
         SET INTENTOS_FALLIDOS = NVL(INTENTOS_FALLIDOS, 0) + 1,
             ID_ESTADO = CASE
                           WHEN NVL(INTENTOS_FALLIDOS, 0) + 1 >= 3 THEN 22
                           ELSE ID_ESTADO
                         END
       WHERE ID_USUARIO = vn_id_usuario;

      PRO_REG_LOG(vs_actor, 'LOGIN_FALLIDO', 'Contrasena incorrecta');
      COMMIT;
      RAISE_APPLICATION_ERROR(-20001, 'Credenciales invalidas.');
    END IF;

    UPDATE PROYECTOPLSQL.TBL_USUARIOS
       SET INTENTOS_FALLIDOS = 0,
           ULTIMO_ACCESO = SYSDATE
     WHERE ID_USUARIO = vn_id_usuario;

    vs_rol := CASE vn_tipo
                WHEN 54 THEN 'ADMIN'
                WHEN 55 THEN 'MEDICO'
                WHEN 56 THEN 'PACIENTE'
                WHEN 57 THEN 'FARMACEUTICO'
                WHEN 58 THEN 'RECEPCION'
                WHEN 59 THEN 'AUDITOR'
                ELSE 'ADMIN'
              END;

    vs_nombre := TRIM(vs_usuario);

    IF vn_tipo = 55 THEN
      BEGIN
        SELECT ID_MEDICO, NOMBRES || ' ' || APELLIDOS
          INTO vn_id_entidad, vs_nombre
          FROM PROYECTOPLSQL.TBL_MEDICOS
         WHERE ID_USUARIO = vn_id_usuario;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;
      END;
    ELSIF vn_tipo = 56 THEN
      BEGIN
        SELECT ID_PACIENTE, NOMBRES || ' ' || APELLIDOS
          INTO vn_id_entidad, vs_nombre
          FROM PROYECTOPLSQL.TBL_PACIENTES
         WHERE ID_USUARIO = vn_id_usuario;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;
      END;
    ELSIF vn_tipo = 57 THEN
      BEGIN
        SELECT ID_FARMACEUTICO, NOMBRES || ' ' || APELLIDOS
          INTO vn_id_entidad, vs_nombre
          FROM PROYECTOPLSQL.TBL_FARMACEUTICOS
         WHERE ID_USUARIO = vn_id_usuario;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;
      END;
    END IF;

    PRO_REG_LOG(vs_actor, 'INICIO_SESION', 'Rol=' || vs_rol);
    COMMIT;
  END PRO_INICIAR_SESION;

  ------------------------------------------------------------------
  -- Cierre de sesion
  ------------------------------------------------------------------
  PROCEDURE PRO_CERRAR_SESION
  (
    vn_id_usuario IN NUMBER
  ) AS
    vs_usuario VARCHAR2(50);
  BEGIN
    SELECT USUARIO INTO vs_usuario
      FROM PROYECTOPLSQL.TBL_USUARIOS
     WHERE ID_USUARIO = vn_id_usuario;

    PRO_REG_LOG(vs_usuario, 'CIERRE_SESION', 'Usuario=' || vs_usuario);
    COMMIT;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      NULL;
  END PRO_CERRAR_SESION;

END PKG_SEGURIDAD;
/
