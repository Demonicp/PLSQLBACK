-- ============================================================
-- MediCitas - Despliegue completo del backend
-- Ejecutar desde la carpeta PLSQLBACK:
--   sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @deploy.sql
-- ADVERTENCIA: crea el esquema desde cero y recarga los datos de prueba.
-- ============================================================

SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK


PROMPT [1/10] Tablas, indices y vista...
@01_ddl/CreacioProyecto.sql


PROMPT [2/10] Secuencias...
@01_ddl/02_secuencias.sql


PROMPT [3/10] Procedimiento de auditoria...
@03_procedimientos/PRO_REG_AUDITORIA.sql


PROMPT [4/10] Paquete de seguridad...
@02_paquetes/PKG_SEGURIDAD.pks
@02_paquetes/PKG_SEGURIDAD.pkb


PROMPT [5/10] Paquete de citas...
@02_paquetes/PKG_CITAS.pks
@02_paquetes/PKG_CITAS.pkb


PROMPT [6/10] Paquete de historias clinicas (HU03)...
@02_paquetes/PKG_HISTORIA.pks
@02_paquetes/PKG_HISTORIA.pkb


PROMPT [7/10] Triggers...
@04_triggers/01_trg_seq.sql
@04_triggers/03_trg_validar_cita.sql
@04_triggers/04_trg_auditoria.sql


PROMPT [8/10] Datos de prueba (auditoria desactivada)...
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_CITAS DISABLE;
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_AGENDAS DISABLE;

@05_datos/datos.sql

ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_CITAS ENABLE;
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_AGENDAS ENABLE;


PROMPT [9/10] Pruebas...
@99_pruebas/test_pkg_seguridad.sql
@99_pruebas/test_hu01_hu02.sql
@99_pruebas/test_hu03.sql


PROMPT [10/10] Despliegue completado.

EXIT