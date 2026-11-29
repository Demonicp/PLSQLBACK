-- ============================================================
-- MediCitas - PKG_SEGURIDAD (especificacion)
-- ============================================================
CREATE OR REPLACE PACKAGE PROYECTOPLSQL.PKG_SEGURIDAD AS
  EXC_CREDENCIALES_INVALIDAS EXCEPTION;
  EXC_USUARIO_BLOQUEADO      EXCEPTION;
  EXC_USUARIO_INACTIVO       EXCEPTION;

  PROCEDURE PRO_INICIAR_SESION
  (
    vs_usuario    IN  VARCHAR2,
    vs_contrasena IN  VARCHAR2,
    vn_id_usuario OUT NUMBER,
    vs_rol        OUT VARCHAR2,
    vn_id_entidad OUT NUMBER,
    vs_nombre     OUT VARCHAR2
  );

  PROCEDURE PRO_CERRAR_SESION
  (
    vn_id_usuario IN NUMBER
  );
END PKG_SEGURIDAD;
/
