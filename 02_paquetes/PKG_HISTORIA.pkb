CREATE OR REPLACE PACKAGE BODY PROYECTOPLSQL.PKG_HISTORIA AS

    PROCEDURE PRO_REGISTRAR_CONSULTA(
        vn_id_cita     IN NUMBER,
        vs_diagnostico IN VARCHAR2,
        vs_notas       IN VARCHAR2
    )
    IS

        vn_estado_cita NUMBER;
        vn_historia    NUMBER;

    BEGIN

        --------------------------------------------------
        -- 1. VALIDAR PARAMETROS
        --------------------------------------------------

        IF vn_id_cita IS NULL THEN

            RAISE_APPLICATION_ERROR(
                -20030,
                'El ID de la cita es obligatorio.'
            );

        END IF;


        IF vs_diagnostico IS NULL
           OR TRIM(vs_diagnostico) IS NULL THEN

            RAISE_APPLICATION_ERROR(
                -20031,
                'El diagnostico es obligatorio.'
            );

        END IF;


        --------------------------------------------------
        -- 2. CONSULTAR Y BLOQUEAR LA CITA
        --------------------------------------------------

        BEGIN

            SELECT ID_ESTADO
            INTO vn_estado_cita
            FROM PROYECTOPLSQL.TBL_CITAS
            WHERE ID_CITA = vn_id_cita
            FOR UPDATE;

        EXCEPTION

            WHEN NO_DATA_FOUND THEN

                RAISE_APPLICATION_ERROR(
                    -20032,
                    'La cita no existe.'
                );

        END;


        --------------------------------------------------
        -- 3. VALIDAR ESTADO DE LA CITA
        --------------------------------------------------

        -- Estado 3: PROGRAMADA
        -- Estado 23: CONFIRMADA

        IF vn_estado_cita NOT IN (3, 23) THEN

            RAISE_APPLICATION_ERROR(
                -20033,
                'La cita no se encuentra en un estado valido para ser atendida.'
            );

        END IF;


        --------------------------------------------------
        -- 4. VALIDAR QUE NO EXISTA HISTORIA PREVIA
        --------------------------------------------------

        SELECT COUNT(*)
        INTO vn_historia
        FROM PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS
        WHERE ID_CITA = vn_id_cita;


        IF vn_historia > 0 THEN

            RAISE_APPLICATION_ERROR(
                -20034,
                'La cita ya tiene una historia clinica registrada.'
            );

        END IF;


        --------------------------------------------------
        -- 5. INSERTAR HISTORIA CLINICA
        --------------------------------------------------

        INSERT INTO PROYECTOPLSQL.TBL_HISTORIAS_CLINICAS (
            ID_CITA,
            DIAGNOSTICO,
            NOTAS_MEDICAS,
            FECHA_ATENCION
        )
        VALUES (
            vn_id_cita,
            vs_diagnostico,
            vs_notas,
            SYSDATE
        );


        --------------------------------------------------
        -- 6. ACTUALIZAR CITA A ATENDIDA
        --------------------------------------------------

        UPDATE PROYECTOPLSQL.TBL_CITAS
        SET ID_ESTADO = 4
        WHERE ID_CITA = vn_id_cita;


        --------------------------------------------------
        -- 7. CONFIRMAR TRANSACCION
        --------------------------------------------------

        COMMIT;


    EXCEPTION

        WHEN OTHERS THEN

            ROLLBACK;

            RAISE;

    END PRO_REGISTRAR_CONSULTA;

END PKG_HISTORIA;
/