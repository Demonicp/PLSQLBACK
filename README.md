# MediCitas · Backend PL/SQL

Backend del proyecto de citas médicas sobre **Oracle XE 21c**, esquema `PROYECTOPLSQL`.
Aquí viven las tablas, los catálogos de parámetros, los paquetes, los triggers, los datos de prueba y
las pruebas de los procedimientos que consume el frontend (Next.js).

> Guía de despliegue paso a paso (backend + frontend): [`deploy.md`](deploy.md).

---

## 1. Entorno y conexión

| Dato | Valor |
| --- | --- |
| Motor | Oracle Database 21c Express Edition (`XE`) |
| Esquema / usuario | `PROYECTOPLSQL` |
| Conexión | `localhost:1521/XE` |
| Tablespaces | `PROYECTOPLSQL_DAT`, `PROYECTOPLSQL_IDX` |
| Clave demo | `TU_CLAVE` (no se versiona) |

> **Replicar:** copia `.env.example` a `.env` y completa `ORACLE_PASSWORD`. El `.env` está en
> `.gitignore`. En los comandos `sqlplus` reemplaza `TU_CLAVE` por esa clave. La prueba de login
> solicita la clave al ejecutarse (`ACCEPT ... HIDE`), así que no queda escrita en el repositorio.

Prueba rápida:

```bash
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE
```

---

## 2. Estructura del proyecto

```
PLSQLBACK/
  .env.example               # plantilla de conexión (sin clave real)
  .gitignore
  01_ddl/
    CreacioProyecto.sql      # DROP + CREATE de las 13 tablas, índices, checks y vista
    02_secuencias.sql        # SEQ_* (ids)
  02_paquetes/
    PKG_SEGURIDAD.pks|.pkb   # login por roles
    PKG_CITAS.pks|.pkb       # HU01/HU02 (reserva y cancelación)
    PKG_HISTORIA.pks|.pkb    # HU03 (registro de consulta)
    PKG_FARMACIA.pks|.pkb    # HU05 (recetas: emitir, dispensar parcial, anular)
  03_procedimientos/
    PRO_REG_AUDITORIA.sql    # registro genérico en LOG_AUDITORIA
  04_triggers/
    01_trg_seq.sql           # TRG_SEQ_* (asignan ids si vienen nulos)
    03_trg_validar_cita.sql  # transiciones inválidas de estado
    04_trg_auditoria.sql     # auditoría de citas y agendas
    05_trg_alerta_stock.sql  # HU06 (STOCK_BAJO / STOCK_AGOTADO)
  05_datos/
    datos.sql                # catálogo + usuarios + pacientes + médicos + agendas + citas
    03_medicamentos.sql      # 14 medicamentos de prueba
    04_historias_recetas.sql # 3 historias y 2 recetas demo
  99_pruebas/
    test_pkg_seguridad.sql
    test_hu01_hu02.sql
    test_hu03.sql
    test_hu05.sql
    test_hu09.sql
  deploy.sql                 # despliegue maestro
  00_legacy/                 # scripts anteriores (fuera del repo: en .gitignore)
```

---

## 3. Modelo de datos

13 tablas:

`TBL_PARAMETROS`, `TBL_USUARIOS`, `TBL_PACIENTES`, `TBL_MEDICOS`, `TBL_FARMACEUTICOS`,
`TBL_AGENDAS_MEDICOS`, `TBL_CITAS`, `TBL_HISTORIAS_CLINICAS`, `TBL_INCAPACIDADES`,
`TBL_MEDICAMENTOS`, `TBL_RECETAS_MEDICAS`, `TBL_DETALLES_RECETAS`, `LOG_AUDITORIA`.

Relaciones principales:

```
TBL_USUARIOS ──< TBL_PACIENTES
             ├─< TBL_MEDICOS ──< TBL_AGENDAS_MEDICOS ──< TBL_CITAS
             └─< TBL_FARMACEUTICOS
TBL_CITAS ──< TBL_HISTORIAS_CLINICAS ──< TBL_INCAPACIDADES
                                   └──< TBL_RECETAS_MEDICAS ──< TBL_DETALLES_RECETAS
TBL_MEDICAMENTOS ──< TBL_DETALLES_RECETAS >── TBL_FARMACEUTICOS
LOG_AUDITORIA  (independiente, sin FKs)
```

### Catálogo `TBL_PARAMETROS` (importante)

Cada fila es un valor de un catálogo. La columna **`NOMBRE` es el tipo** y **`VALOR` es el dato**:

| ID_PARAMETRO | ID_TIPO | NOMBRE | VALOR |
| --- | --- | --- | --- |
| 12 | 71 | `ESPECIALIDAD` | Cardiología |
| 6 | 51 | `GENERO` | Masculino |
| 8 | 61 | `TIPO_SANGRE` | O+ |
| 3 | 11 | `ESTADO_CITA` | Programada |

> Al hacer JOINs para mostrar texto se debe usar `p.VALOR`, **no** `p.NOMBRE`
> (usar `NOMBRE` devuelve literalmente “ESPECIALIDAD”, “GENERO”, etc.).

### Estados usados por el frontend

| Dato | IDs |
| --- | --- |
| Estado cita | `3` Programada, `23` Confirmada, `4` Atendida, `5` Cancelada, `24` No asistió |
| Estado agenda (bloque) | `60` con cupo, `61` lleno, `62` cancelado, `63` vencido |
| Estado receta | `29` emitida, `30` parcial, `31` dispensada, `32` anulada |
| Estado detalle receta | `33` pendiente, `34` parcial, `35` dispensado, `36` anulado |
| Tipo de entidad (rol) | `54` Admin, `55` Médico, `56` Paciente, `57` Farmacéutico, `58` Recepción, `59` Auditor |

> **Recetas (HU05):** el médico emite (`29`/`33`). Al dispensar, cada detalle entrega lo que haya
> en stock: si queda pendiente pasa a `34`; si se completa a `35`. La receta es `30` mientras algún
> detalle tenga pendiente y `31` cuando todos están en `35`. La anulación deja los pendientes en
> `36` y la receta en `32`. El `ID_FARMACEUTICO` del detalle registra quién entregó y `LOG_AUDITORIA`
> guarda cada dispensación.

---

## 4. Agenda por bloques y citas de 1 h 30 min

- `TBL_AGENDAS_MEDICOS` representa un **bloque de atención**, por ejemplo **07:00–12:00** o **14:00–19:00**.
- Cada cita dura **90 minutos** (`PKG_CITAS.C_DURACION_MINUTOS = 90`).
- En un bloque de 5 h caben **3 citas**:

```
Bloque 07:00–12:00
  07:00–08:30  (cupo 1)
  08:30–10:00  (cupo 2)
  10:00–11:30  (cupo 3)
  11:30–12:00  → no cabe otra cita de 90 min
```

La disponibilidad se calcula con `PKG_CITAS.FN_AGENDA_TIENE_CUPO`: recorre los inicios alineados a
90 minutos desde el comienzo del bloque y descarta los que se cruzan con citas activas (`3`/`23`).

---

## 5. Objetos PL/SQL

### `PRO_REG_AUDITORIA`

Inserta en `LOG_AUDITORIA` con `SEQ_LOG` y el actor leído con
`SYS_CONTEXT('USERENV','CLIENT_IDENTIFIER')` (lo fija el procedimiento con
`DBMS_SESSION.SET_IDENTIFIER`). Lo usan los triggers de auditoría.

### `PKG_SEGURIDAD`

```sql
PROCEDURE PRO_INICIAR_SESION(
  vs_usuario    IN  VARCHAR2,
  vs_contrasena IN  VARCHAR2,
  vn_id_usuario OUT NUMBER,
  vs_rol        OUT VARCHAR2,
  vn_id_entidad OUT NUMBER,
  vs_nombre     OUT VARCHAR2);

PROCEDURE PRO_CERRAR_SESION(vn_id_usuario IN NUMBER);
```

- Compara `RAWTOHEX(STANDARD_HASH(clave, 'SHA256'))` contra `TBL_USUARIOS.CONTRASENA`.
- Valida estados: `1` activo, `2` inactivo, `22` bloqueado.
- Suma `INTENTOS_FALLIDOS`; al tercer fallo deja el usuario en `22` (bloqueado).
- Deriva el rol desde `ID_TIPO_ENTIDAD` (`54..59`) y busca `id_entidad`/`nombre` en
  `TBL_MEDICOS`, `TBL_PACIENTES` o `TBL_FARMACEUTICOS`.
- Registra `INICIO_SESION` / `LOGIN_FALLIDO` y hace `COMMIT` antes de lanzar la excepción.
- Códigos: `-20001` credenciales, `-20002` bloqueado, `-20003` inactivo.

### `PKG_CITAS`

```sql
C_DURACION_MINUTOS CONSTANT NUMBER := 90;

FUNCTION FN_AGENDA_TIENE_CUPO(vn_id_agenda IN NUMBER) RETURN CHAR;

PROCEDURE PRO_RESERVAR_CITA(
  vn_id_paciente IN  NUMBER,
  vn_id_agenda   IN  NUMBER,
  vs_inicio      IN  VARCHAR2,      -- 'YYYY-MM-DD HH24:MI:SS'
  vs_motivo      IN  VARCHAR2 DEFAULT NULL,
  vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
  vn_id_cita     OUT NUMBER);

PROCEDURE PRO_CANCELAR_CITA(
  vn_id_cita IN NUMBER,
  vs_motivo  IN VARCHAR2 DEFAULT NULL,
  vs_actor   IN VARCHAR2 DEFAULT 'SISTEMA');

PROCEDURE PRO_CANCELAR_CITAS_MEDICO(
  vn_id_medico IN  NUMBER,
  vd_fecha     IN  DATE,
  vs_motivo    IN  VARCHAR2 DEFAULT 'Cancelacion masiva por inasistencia medica',
  vs_actor     IN  VARCHAR2 DEFAULT 'SISTEMA',
  vn_total     OUT NUMBER);
```

**Flujo de `PRO_RESERVAR_CITA` (HU01):**

1. `DBMS_SESSION.SET_IDENTIFIER(vs_actor)`.
2. Bloquea **todos los bloques del médico en esa fecha** (`SELECT ... FOR UPDATE`, ordenados por
   `ID_AGENDA`) para serializar reservas del día.
3. Valida: bloque activo, cita dentro del bloque, inicio alineado a 90 min y cupo disponible.
4. Verifica que el paciente exista.
5. Busca solapamiento con citas activas del médico ese día (aunque estén en otro bloque).
6. `INSERT` de la cita con `FECHA_HORA_INICIO`/`FECHA_HORA_FIN` (`SEQ_CITA`).
7. Recalcula el estado del bloque (`60`/`61`).
8. `COMMIT`.

**Cancelación (HU02):** actualiza la cita a `5` + `MOTIVO_CANCELACION` y recalcula el bloque
(vuelve a `60` si recupera cupo; `63` si el bloque ya venció).

**Cancelación masiva (HU09):** solo el usuario `ADMIN` puede ejecutarla. El paquete resuelve
`vs_actor` contra `TBL_USUARIOS` y exige tipo `54`; valida el médico; hace `BULK COLLECT` de las
citas `3/23` del médico en la fecha y `FORALL UPDATE` a `5`; recalcula los bloques; audita
`CANCELACION_MASIVA`; `vn_total` devuelve cuántas canceló. Los triggers `TRG_VALIDAR_CITA` y
`TRG_AUDITORIA_CITAS` también actúan. Prueba: `test_hu09.sql`.

Códigos: `-20010` sin cupo (`EXC_MEDICO_OCUPADO`), `-20011` agenda inexistente,
`-20012` cita inexistente, `-20013` no cancelable, `-20014` paciente inexistente, `-20015` hora inválida,
`-20016` solapamiento, `-20017` médico inexistente, `-20018` la cancelación masiva es solo para admin.

### `PKG_HISTORIA` (HU03)

```sql
PROCEDURE PRO_REGISTRAR_CONSULTA(
  vn_id_cita     IN NUMBER,
  vs_diagnostico IN VARCHAR2,
  vs_notas       IN VARCHAR2);
```

- Bloquea la cita (`FOR UPDATE`) y valida que esté en estado `3` (Programada) o `23` (Confirmada).
- Verifica que la cita no tenga ya una historia clínica.
- Inserta en `TBL_HISTORIAS_CLINICAS` (el `ID_HISTORIA` lo asigna `TRG_SEQ_HISTORIAS`) y pasa la
  cita a `4` (Atendida).
- `COMMIT` al final; errores `-20030` a `-20034`.

### `PKG_FARMACIA` (HU05 / HU06)

```sql
PROCEDURE PRO_EMITIR_RECETA(
  vn_id_historia IN  NUMBER,
  vs_items_json  IN  CLOB,               -- [{"medicamentoId":1,"cantidad":5,"indicaciones":"..."}]
  vn_id_medico   IN  NUMBER DEFAULT NULL,
  vs_actor       IN  VARCHAR2 DEFAULT 'SISTEMA',
  vn_id_receta   OUT NUMBER);

PROCEDURE PRO_DISPENSAR_RECETA(
  vn_id_receta       IN NUMBER,
  vn_id_farmaceutico IN NUMBER DEFAULT NULL,
  vs_actor           IN VARCHAR2 DEFAULT 'SISTEMA');

PROCEDURE PRO_ANULAR_RECETA(
  vn_id_receta IN NUMBER,
  vs_motivo    IN VARCHAR2 DEFAULT NULL,
  vn_id_medico IN NUMBER DEFAULT NULL,
  vs_actor     IN VARCHAR2 DEFAULT 'SISTEMA');
```

**Emitir:** valida historia, receta única, médico dueño, medicamentos y cantidades. No exige stock:
la receta nace `29` y cada detalle `33` con `CANTIDAD_PENDIENTE = CANTIDAD`. Audita `EMITIR_RECETA`.

**Dispensar:** bloquea la receta y cada medicamento (`FOR UPDATE`). Calcula
`entrega = LEAST(cantidad_pendiente, stock_disponible)`, descuenta stock y deja el detalle `34`
si queda pendiente o `35` si se completa. La receta pasa a `30` (algo pendiente) o `31` (todo
completo). Si no se entrega nada, igual queda `30/34` para reintentar. Audita `DISPENSAR_RECETA`.

**Anular:** solo recetas `29`/`30`; los detalles pendientes pasan a `36` y la receta a `32`. Lo ya
dispensado (`35`) se conserva y no se devuelve stock. Errores `-20040..-20054`.

### `TRG_ALERTA_STOCK` (HU06)

Después de cada `UPDATE` de `STOCK_DISPONIBLE`, si el nuevo stock queda en o por debajo del mínimo,
registra `STOCK_BAJO` o `STOCK_AGOTADO` en `LOG_AUDITORIA` mediante `PRO_REG_AUDITORIA`.

### Triggers

| Trigger | Función |
| --- | --- |
| `TRG_SEQ_*` | Asignan el ID con `SEQ_*` **solo si viene NULL** (respeta los IDs del seed) |
| `TRG_AUDITORIA_CITAS` | Registra alta/cambio de estado/cancelación en `LOG_AUDITORIA` |
| `TRG_AUDITORIA_AGENDAS` | Registra cambios de estado del bloque |
| `TRG_VALIDAR_CITA` | Impide cancelar una cita ya cancelada o atendida |
| `TRG_ALERTA_STOCK` | HU06: registra stock bajo/agotado tras descontar inventario |

> No existe `TRG_AGENDA_POR_CITA`: un trigger de fila no puede consultar `TBL_CITAS` sin error de
> tabla mutante. La sincronización agenda↔cita la hace `PKG_CITAS`.

---

## 6. Nomenclatura

| Elemento | Convención |
| --- | --- |
| Procedimiento | `PRO_...` |
| Trigger | `TRG_...` |
| Secuencia | `SEQ_...` |
| Excepción | `EXC_...` |
| Variable local | `v_...` |
| Parámetro IN number | `vn_...` (minúscula) |
| Parámetro IN varchar | `vs_...` (minúscula) |

---

## 7. Cómo lo llama el frontend

El frontend **no** tiene una ruta REST por procedimiento. Usa **Server Actions** de Next.js:
el formulario llama una función del servidor, esa función usa el repositorio Oracle y el
repositorio ejecuta el bloque PL/SQL con `oracledb`:

```ts
// src/lib/data/oracle/repository.ts
connection.execute(
  `BEGIN PKG_CITAS.PRO_RESERVAR_CITA(:paciente, :agenda, :inicio, :motivo, :actor, :id); END;`,
  {
    paciente: input.pacienteId,
    agenda: input.agendaId,
    inicio: oracleLocalDate(input.inicio), // 'YYYY-MM-DD HH24:MI:SS' (Bogotá)
    motivo: input.motivo ?? null,
    actor: "web",
    id: { dir: BIND_OUT, type: NUMBER },
  }
);
```

- `:id` es `BIND_OUT`: devuelve el `ID_CITA` creado.
- `RAISE_APPLICATION_ERROR` llega como error de `oracledb`; el repositorio lo traduce a un mensaje.
- Los `COMMIT` están dentro de los procedimientos.

El detalle del lado frontend está en `PLSQL FRONT/PLSQL/docs/ARQUITECTURA.md`.

---

## 8. Despliegue (pasos)

> **Advertencia:** `CreacioProyecto.sql` elimina y recrea las 13 tablas. Se pierden los datos actuales;
> `datos.sql` los vuelve a cargar.

Desde la carpeta `PLSQLBACK` (los `@` son relativos a la carpeta actual):

```bash
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @01_ddl/CreacioProyecto.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @01_ddl/02_secuencias.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @03_procedimientos/PRO_REG_AUDITORIA.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_SEGURIDAD.pks
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_SEGURIDAD.pkb
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_CITAS.pks
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_CITAS.pkb
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_HISTORIA.pks
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_HISTORIA.pkb
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_FARMACIA.pks
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @02_paquetes/PKG_FARMACIA.pkb
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @04_triggers/01_trg_seq.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @04_triggers/03_trg_validar_cita.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @04_triggers/04_trg_auditoria.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @04_triggers/05_trg_alerta_stock.sql

-- desactivar auditoría durante la carga
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_CITAS DISABLE;
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_AGENDAS DISABLE;

sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @05_datos/datos.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @05_datos/03_medicamentos.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @05_datos/04_historias_recetas.sql

ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_CITAS ENABLE;
ALTER TRIGGER PROYECTOPLSQL.TRG_AUDITORIA_AGENDAS ENABLE;

-- pruebas
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_pkg_seguridad.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_hu01_hu02.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_hu03.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_hu05.sql
sqlplus PROYECTOPLSQL/"TU_CLAVE"@localhost:1521/XE @99_pruebas/test_hu09.sql
```

> `test_pkg_seguridad.sql` usa `NuevaPassword1`, la clave de login de los usuarios demo.
> La conexión `sqlplus` usa la clave de Oracle de tu `.env` (reemplaza `TU_CLAVE`).

También existe `deploy.sql` con todo el orden anterior. Si se usa, ejecutarlo desde `PLSQLBACK`
para que los `@` encuentren los archivos.

### Notas de los datos

- 59 parámetros, 115 usuarios (incluye `ADMIN`, `RECEPCION`, `AUDITOR`, `FARMACEUTICO01/02`),
  100 pacientes, 10 médicos y 2 farmacéuticos.
- 440 bloques: 07:00–12:00 y 14:00–19:00.
- 864 citas de 1 h 30 min (patrones 0/1/2/3 citas por bloque).
- 14 medicamentos; 3 historias y 2 recetas demo (la segunda queda parcial con Salbutamol).
- Secuencias: `SEQ_AGENDA` = 441, `SEQ_CITA` = 865, `SEQ_HISTORIA` = 4, `SEQ_RECETA` = 3,
  `SEQ_DETALLE` = 5 y `SEQ_MEDICAMENTO` = 15.

---

## 9. Verificación rápida

```sql
-- catálogo
SELECT COUNT(*) FROM TBL_PARAMETROS;              -- 59
-- recetas demo
SELECT COUNT(*) FROM TBL_MEDICAMENTOS;            -- 14
SELECT COUNT(*) FROM TBL_HISTORIAS_CLINICAS;      -- 3 (más las de las pruebas)
SELECT COUNT(*) FROM TBL_RECETAS_MEDICAS;         -- 2 (más las de las pruebas)
-- disponibilidad de un bloque
SELECT ID_AGENDA, TO_CHAR(FECHA_HORA_INICIO,'HH24:MI') || '-' ||
       TO_CHAR(FECHA_HORA_FIN,'HH24:MI') AS BLOQUE, ID_ESTADO
  FROM TBL_AGENDAS_MEDICOS
 WHERE ID_MEDICO = 1 AND TRUNC(FECHA_HORA_INICIO) = TRUNC(SYSDATE);
-- cupos libres del bloque (PL/SQL)
SELECT PKG_CITAS.FN_AGENDA_TIENE_CUPO(141) FROM DUAL;
-- citas con su hora
SELECT ID_CITA, TO_CHAR(FECHA_HORA_INICIO,'HH24:MI') || '-' ||
       TO_CHAR(FECHA_HORA_FIN,'HH24:MI') AS CITA, ID_ESTADO
  FROM TBL_CITAS WHERE ID_AGENDA = 141;
-- estado de compilación
SELECT OBJECT_NAME, OBJECT_TYPE, STATUS FROM USER_OBJECTS
 WHERE OBJECT_NAME LIKE 'PKG_%' OR OBJECT_TYPE = 'PROCEDURE';
```

---

## 10. Usuarios de prueba (login)

| Rol | Usuario | Clave |
| --- | --- | --- |
| Administrador | `ADMIN` | `NuevaPassword1` |
| Recepción | `RECEPCION` | `NuevaPassword1` |
| Médico | `dr.jhon.cano` | `NuevaPassword1` |
| Paciente | `sergio.rivera` | `NuevaPassword1` |
| Farmacéutico | `FARMACEUTICO01` | `NuevaPassword1` |
| Auditor | `AUDITOR` | `NuevaPassword1` |

> Todos los usuarios demo comparten `NuevaPassword1`. La clave de **conexión a Oracle**
> (`PROYECTOPLSQL`) es distinta y **no se versiona**: vive en el `.env` del backend y en el
> `.env.local` del frontend.

---

## 11. Problemas frecuentes

| Síntoma | Causa / solución |
| --- | --- |
| `ORA-01017` | Usuario/clave incorrectos o cuenta bloqueada |
| `ORA-12514` | Servicio distinto a `XE`; revisar `lsnrctl status` |
| `ORA-00942` al compilar paquetes | Faltan tablas: ejecutar primero `01_ddl` |
| `ORA-04098` / objeto inválido | Recompilar con `ALTER PACKAGE ... COMPILE` y revisar `USER_ERRORS` |
| `ORA-20010` en reserva | El bloque no tiene cupos o ya está ocupado |
| `ORA-20015` | La hora no está alineada a 1 h 30 min o se sale del bloque |
| `ORA-20016` | El médico ya tiene una cita en ese horario (otro bloque del día) |
| En el frontend se ve “ESPECIALIDAD” | Se usó `NOMBRE` en vez de `VALOR` del catálogo |

---

## 12. Convenciones de trabajo

- Todo el DDL usa `PROYECTOPLSQL.` como prefijo y `SET DEFINE OFF`.
- Los scripts deben ser re-ejecutables: DDL con `DROP ... CASCADE CONSTRAINTS PURGE`, secuencias con
  `DROP` previo, paquetes/triggers con `CREATE OR REPLACE`.
- Cualquier cambio de duración de cita debe hacerse en **dos lugares**:
  `PKG_CITAS.C_DURACION_MINUTOS` y `DURACION_CITA_MINUTOS` del frontend.
- Regenerar datos implica actualizar `SEQ_AGENDA` y `SEQ_CITA`.
