# Universidad del Valle
**Facultad de Ingeniería**  
**Escuela de Ingeniería de Sistemas y Computación**  
**Bases de Datos I - Proyecto: PL/SQL**

---

## Normas para la Entrega del Proyecto
1. Se van a realizar 3 entregas incrementales.
2. Se va a realizar en equipo de 5 personas.
3. Se deberá entregar una aplicación funcional.

---

## Información General
* **Título de la Presentación:** Diseño de Sistemas de citas médicas
* **Documento de Requerimientos:** Base de Datos y PL/SQL de citas médicas
* **Objetivo:** Este documento detalla los requerimientos para el desarrollo de un sistema de gestión de citas médicas. Nos enfocaremos en el diseño de la base de datos relacional (Oracle) y la lógica de negocio implementada con PL/SQL para asegurar la integridad, seguridad y consistencia del sistema.

---

## Historias de Usuario con Entidades y Atributos

### 1. Módulo de Citas y Control de Concurrencia

#### HU01 - Reserva de Citas sin Solapamiento
* **Historia:** Como Paciente / Recepcionista, quiero programar una cita médica, para asegurar atención en un horario disponible sin que se generen cruces.
* **Entidades e Atributos Intervinientes:**
  * `AGENDA_MEDICO`: `id_agenda`, `id_medico`, `fecha_hora_inicio`, `fecha_hora_fin`, `disponible`
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
* **Criterios PL/SQL:** Procedimiento en `PKG_CITAS` con bloqueo pesimista (`SELECT ... FOR UPDATE`) sobre la disponibilidad en `AGENDA_MEDICO`. Lanza la excepción `EXC_MEDICO_OCUPADO` si el bloque está ocupado.

#### HU02 - Cancelación de Citas
* **Historia:** Como Sistema / Recepcionista, quiero cambiar el estado de una cita a `'CANCELADA'` y liberar automáticamente el horario en la agenda.
* **Entidades e Atributos Intervinientes:**
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
  * `AGENDA_MEDICO`: `id_agenda`, `id_medico`, `fecha_hora_inicio`, `fecha_hora_fin`, `disponible`
* **Criterios PL/SQL:** Trigger o procedimiento que actualice `CITAS_MEDICAS.estado = 'CANCELADA'` y retorne `AGENDA_MEDICO.disponible = 'S'`.

---

### 2. Expediente Médico y Diagnósticos

#### HU03 - Registro de Consulta Médica
* **Historia:** Como Médico, quiero registrar el diagnóstico y las notas clínicas al finalizar una consulta, para actualizar la historia clínica del paciente.
* **Entidades e Atributos Intervinientes:**
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
  * `HISTORIA_CLINICA`: `id_historia`, `id_cita`, `diagnostico`, `notas_medicas`, `fecha_atencion`
* **Criterios PL/SQL:** Procedimiento transaccional en `PKG_HISTORIA` que cree la entrada en `HISTORIA_CLINICA` y actualice `CITAS_MEDICAS.estado = 'ATENDIDA'` en la misma unidad de trabajo (`COMMIT`).

#### HU04 - Verificación de Estado de la Cita
* **Historia:** Como Sistema, quiero impedir el registro de notas o diagnósticos si la cita no se encuentra en estado `'PROGRAMADA'`.
* **Entidades e Atributos Intervinientes:**
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
  * `HISTORIA_CLINICA`: `id_historia`, `id_cita`, `diagnostico`, `notas_medicas`, `fecha_atencion`
* **Criterios PL/SQL:** Trigger `BEFORE INSERT` en `HISTORIA_CLINICA` que consulta el campo `estado` en `CITAS_MEDICAS` y cancela la operación con `RAISE_APPLICATION_ERROR` si la cita no es válida.

---

### 3. Farmacia, Stock y Prescripción

#### HU05 - Prescripción y Descuento de Stock
* **Historia:** Como Médico / Farmacéutico, quiero prescribir medicamentos y registrar su entrega, para descontar de forma consistente el inventario.
* **Entidades e Atributos Intervinientes:**
  * `RECETAS_MEDICAS`: `id_receta`, `id_historia`, `fecha_emision`
  * `DETALLE_RECETA`: `id_detalle`, `id_receta`, `id_medicamento`, `cantidad`, `dosis`
  * `MEDICAMENTOS`: `id_medicamento`, `nombre`, `descripcion`, `presentacion`
  * `STOCK_FARMACIA`: `id_stock`, `id_medicamento`, `cantidad_disponible`, `cantidad_minima`
* **Criterios PL/SQL:** Procedimiento en `PKG_FARMACIA` que inserte la receta y valide/descuente el campo `cantidad_disponible` en `STOCK_FARMACIA` con control transaccional (`FOR UPDATE`).

#### HU06 - Alerta de Stock Mínimo
* **Historia:** Como Sistema, quiero detectar cuando la cantidad de un medicamento cae por debajo de su umbral mínimo.
* **Entidades e Atributos Intervinientes:**
  * `STOCK_FARMACIA`: `id_stock`, `id_medicamento`, `cantidad_disponible`, `cantidad_minima`
  * `LOG_AUDITORIA`: `id_log`, `usuario_oracle`, `accion`, `tabla_afectada`, `detalles`, `fecha_hora`
* **Criterios PL/SQL:** Trigger `AFTER UPDATE` sobre `STOCK_FARMACIA` que evalúa si `cantidad_disponible < cantidad_minima` e inserta una alerta en `LOG_AUDITORIA`.

---

### 4. Seguridad y Auditoría HIPAA

#### HU07 - Control de Acceso por Roles (VPD / RLS)
* **Historia:** Como Oficial de Privacidad, quiero limitar la lectura de historias clínicas para que cada médico consulte solo las de sus pacientes.
* **Entidades e Atributos Intervinientes:**
  * `HISTORIA_CLINICA`: `id_historia`, `id_cita`, `diagnostico`, `notas_medicas`, `fecha_atencion`
  * `MEDICOS`: `id_medico`, `documento`, `nombre`, `apellido`, `id_especialidad`, `email`, `telefono`
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
* **Criterios PL/SQL:** Implementación de roles (`ROLE_MEDICO`, `ROLE_RECEPCION`) y política `DBMS_RLS` sobre `HISTORIA_CLINICA` filtrando según la relación entre `MEDICOS` y `CITAS_MEDICAS`.

#### HU08 - Auditoría de Modificaciones a Datos Sensibles
* **Historia:** Como Auditor, quiero registrar los cambios o eliminaciones en el diagnóstico o notas médicas.
* **Entidades e Atributos Intervinientes:**
  * `HISTORIA_CLINICA`: `id_historia`, `id_cita`, `diagnostico`, `notas_medicas`, `fecha_atencion`
  * `LOG_AUDITORIA`: `id_log`, `usuario_oracle`, `accion`, `tabla_afectada`, `detalles`, `fecha_hora`
* **Criterios PL/SQL:** Trigger de auditoría `AFTER UPDATE OR DELETE` sobre `HISTORIA_CLINICA` que guarda en `LOG_AUDITORIA` la acción realizada, el usuario Oracle, la fecha/hora y los valores anteriores (`:OLD`) y nuevos (`:NEW`).

---

### 5. Procesamiento Masivo y Reportes

#### HU09 - Cancelación Masiva por Inasistencia Médica
* **Historia:** Como Administrador, quiero cancelar todas las citas programadas de un médico en una fecha específica por imprevistos.
* **Entidades e Atributos Intervinientes:**
  * `AGENDA_MEDICO`: `id_agenda`, `id_medico`, `fecha_hora_inicio`, `fecha_hora_fin`, `disponible`
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
  * `LOG_AUDITORIA`: `id_log`, `usuario_oracle`, `accion`, `tabla_afectada`, `detalles`, `fecha_hora`
* **Criterios PL/SQL:** Procedimiento optimizado con `BULK COLLECT` y `FORALL` que actualiza masivamente el campo `estado = 'CANCELADA'` en `CITAS_MEDICAS` e inserta la trazabilidad en `LOG_AUDITORIA`.

#### HU10 - Reporte en Lote de Atención y Prescripción
* **Historia:** Como Gerente General, quiero consolidar un resumen de las citas atendidas, canceladas y recetas emitidas en un período.
* **Entidades e Atributos Intervinientes:**
  * `CITAS_MEDICAS`: `id_cita`, `id_paciente`, `id_agenda`, `estado`, `fecha_registro`
  * `RECETAS_MEDICAS`: `id_receta`, `id_historia`, `fecha_emision`
* **Criterios PL/SQL:** Función o procedimiento que mediante cursores explícitos o colecciones devuelva/procese los indicadores del período seleccionado.