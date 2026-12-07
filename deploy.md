# Despliegue de MediCitas — paso a paso

Guía para replicar el proyecto desde cero: **backend PL/SQL (Oracle XE 21c)** y **frontend (Next.js 16)**.

- Backend: <https://github.com/Demonicp/PLSQLBACK.git>
- Frontend: <https://github.com/Demonicp/PLSQLFRONT.git>

---

## 1. Requisitos

- **Git**
- **Node.js 24** y **pnpm 11** (solo pnpm):

  ```bash
  corepack enable
  corepack prepare pnpm@11.21.0 --activate
  ```

- **Oracle XE 21c** encendido (`OracleServiceXE`, listener 1521) con `sqlplus` o SQL Developer.
- Usuario `PROYECTOPLSQL` y tablespaces `PROYECTOPLSQL_DAT` / `PROYECTOPLSQL_IDX`
  (si no existen, se crean en el paso 3).

---

## 2. Clonar los repos

```bash
git clone https://github.com/Demonicp/PLSQLBACK.git
git clone https://github.com/Demonicp/PLSQLFRONT.git
```

---

## 3. Preparar Oracle (solo si es una BD nueva)

Conéctate como **SYSDBA** (`sqlplus / as sysdba` o SQL Developer como SYSDBA) y revisa:

```sql
SELECT tablespace_name FROM dba_tablespaces WHERE tablespace_name LIKE 'PROYECTOPLSQL%';
SELECT username FROM dba_users WHERE username = 'PROYECTOPLSQL';
```

Si **no existen**, créalos. Ajusta la ruta del datafile a la de tu Oracle
(`SELECT name FROM v$datafile;`):

```sql
CREATE TABLESPACE PROYECTOPLSQL_DAT
  DATAFILE 'C:\ORACLEXE\oradata\XE\PROYECTOPLSQL_DAT.DBF'
  SIZE 100M AUTOEXTEND ON NEXT 10M MAXSIZE UNLIMITED;

CREATE TABLESPACE PROYECTOPLSQL_IDX
  DATAFILE 'C:\ORACLEXE\oradata\XE\PROYECTOPLSQL_IDX.DBF'
  SIZE 50M AUTOEXTEND ON NEXT 10M MAXSIZE UNLIMITED;

-- En XE el usuario se crea en el contenedor actual
ALTER SESSION SET "_ORACLE_SCRIPT" = true;

CREATE USER PROYECTOPLSQL IDENTIFIED BY "SuClaveSegura123"
  DEFAULT TABLESPACE PROYECTOPLSQL_DAT
  TEMPORARY TABLESPACE TEMP
  QUOTA UNLIMITED ON PROYECTOPLSQL_DAT
  QUOTA UNLIMITED ON PROYECTOPLSQL_IDX
  ACCOUNT UNLOCK;

GRANT CONNECT, RESOURCE, CREATE VIEW TO PROYECTOPLSQL;
```

> `SuClaveSegura123` es un ejemplo: cada uno pone su propia clave. **No** es la clave de login de la app.

---

## 4. Crear el esquema y cargar los datos

```bash
cd PLSQLBACK
sqlplus PROYECTOPLSQL/"SuClaveSegura123"@localhost:1521/XE @deploy.sql
```

`deploy.sql` hace todo en orden:

1. Tablas, índices, checks y vista.
2. Secuencias.
3. `PRO_REG_AUDITORIA`.
4. `PKG_SEGURIDAD` (spec + body).
5. `PKG_CITAS` (spec + body).
6. `PKG_HISTORIA` (HU03: registro de consulta).
7. `PKG_FARMACIA` (HU05: emitir, dispensar parcial/completa y anular).
8. Triggers (incluye `TRG_ALERTA_STOCK` de HU06).
9. Datos de prueba: `datos.sql`, 14 medicamentos, historias y recetas demo.
10. Pruebas (HU01/HU02, HU03, HU05 y HU09).

> Es **destructivo**: borra y recrea las tablas. Ejecútalo **desde `PLSQLBACK`** para que los `@` encuentren los archivos.
> Si `sqlplus` no está en el PATH: `C:\ORACLEXE\dbhomeXE\bin\sqlplus.exe`.

Verificación rápida:

```sql
SELECT COUNT(*) FROM TBL_PARAMETROS;   -- 59
SELECT COUNT(*) FROM TBL_CITAS;        -- 864 (+ citas de prueba)
SELECT COUNT(*) FROM TBL_MEDICAMENTOS; -- 14
SELECT COUNT(*) FROM TBL_RECETAS_MEDICAS; -- 2 (+ las de las pruebas)
SELECT OBJECT_NAME, STATUS FROM USER_OBJECTS WHERE STATUS = 'INVALID'; -- sin filas
```

---

## 5. Configurar y ejecutar el frontend

```bash
cd PLSQLFRONT
pnpm install
```

Crea `.env.local` (o copia `.env.local.example`):

```env
DATA_SOURCE=oracle
ORACLE_USER=PROYECTOPLSQL
ORACLE_PASSWORD=SuClaveSegura123
ORACLE_CONNECT_STRING=localhost:1521/XE
ORACLE_POOL_MIN=1
ORACLE_POOL_MAX=4
AUTH_SECRET=<generar>
```

Genera `AUTH_SECRET`:

```bash
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

Prueba la conexión y arranca:

```bash
pnpm db:check
pnpm dev
```

Abre <http://localhost:3000>.

---

## 6. Iniciar sesión

La clave de **login de la app** es la misma para todos los usuarios demo: **`NuevaPassword1`**

| Rol | Usuario |
| --- | --- |
| Administrador | `ADMIN` |
| Recepción | `RECEPCION` |
| Médico | `dr.jhon.cano` |
| Paciente | `sergio.rivera` |
| Farmacéutico | `FARMACEUTICO01` |
| Auditor | `AUDITOR` |

> `SuClaveSegura123` (o la que elijas) es la clave **de conexión a Oracle**, no la de login.

---

## 7. Verificación

- Cada rol entra a su inicio y solo ve sus rutas/datos:
  - Paciente/médico → `/citas` y solo lo suyo.
  - Farmacéutico → `/farmacia` y `/recetas`.
  - Auditor → `/auditoria`, `/reportes` y `/seguridad`.
- Crear cita: paciente para sí, médico para un paciente con él mismo, recepción/admin para cualquiera.
- Horarios: bloques 07:00–12:00 / 14:00–19:00 y citas de **1 h 30 min**
  (`07:00–08:30`, `08:30–10:00`, `10:00–11:30`).
- Recetas: el médico emite; el farmacéutico/admin dispensa parcial o completa. Si falta stock,
  la receta queda **Parcial** y se puede completar luego; el médico dueño o el admin puede anular.
- Stock: cada salida que deje el medicamento en o bajo el mínimo registra `STOCK_BAJO` o
  `STOCK_AGOTADO` en Auditoría (HU06).
- Opcional:

  ```bash
  pnpm typecheck
  pnpm lint
  pnpm build
  ```

---

## Alternativas y notas

- **Sin Oracle** (solo ver el frontend): en `.env.local` pon `DATA_SOURCE=mock`, ejecuta `pnpm dev`
  y entra con `admin.demo`, `medico.demo`, `paciente.demo`, `farmaceutico.demo`, `recepcion.demo`
  o `auditor.demo` — clave `demo1234`.
- **PDB `XEPDB1`**: crea el usuario dentro del PDB y cambia
  `ORACLE_CONNECT_STRING=localhost:1521/XEPDB1` (en `.env.local` y en los `sqlplus`).
- **Versión de Oracle**: el DDL usa `NONEDITIONABLE` (21c). En 19c o anterior habría que quitarlo.
- Los scripts **no** crean el usuario/tablespaces: eso es el paso 3.
- `deploy.sql` incluye las pruebas; `test_hu01_hu02.sql` deja 3 citas de prueba, `test_hu05.sql`
  deja una receta completa y otra anulada (además de ajustar stock) y `test_hu09.sql` cancela citas
  activas de un médico en una fecha futura. Si quieres datos limpios, ejecuta los scripts uno a uno
  sin las pruebas.
- La clave de conexión Oracle **no se versiona**; vive en `.env` / `.env.local`.
  La clave de login demo (`NuevaPassword1`) está hasheada en `05_datos/datos.sql`.
