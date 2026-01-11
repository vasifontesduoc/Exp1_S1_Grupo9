----------------------------------------------------------------------------
-- SOLUCIÓN A LOS CASOS
-- Grupo 9 / Valeria Sifontes y Bastián Valdivia
----------------------------------------------------------------------------

-- CASO 1
-- TABLA CLIENTE_TODOSUMA

-- DECLARACIÓN DE VARIABLES BIND
VARIABLE b_run_cliente NUMBER;
VARIABLE b_peso_normal NUMBER;
VARIABLE b_extra_tramo1 NUMBER;
VARIABLE b_extra_tramo2 NUMBER;
VARIABLE b_extra_tramo3 NUMBER;
VARIABLE b_limite_tramo1 NUMBER;
VARIABLE b_limite_tramo2 NUMBER;

-- ASIGNACIÓN DE VALORES
EXEC :b_run_cliente := 21300628; 
EXEC :b_peso_normal := 1200;
EXEC :b_extra_tramo1 := 100;
EXEC :b_extra_tramo2 := 300;
EXEC :b_extra_tramo3 := 550;
EXEC :b_limite_tramo1 := 1000000;
EXEC :b_limite_tramo2 := 3000000;

-- permiso para enviar a pantalla
SET SERVEROUTPUT ON;

-- variables locales
DECLARE
    v_nro_cliente       cliente.nro_cliente%TYPE;
    v_run_formateado    VARCHAR2(20);
    v_nombre_completo   VARCHAR2(200);
    v_tipo_cliente      tipo_cliente.nombre_tipo_cliente%TYPE;
    v_monto_total_cred  NUMBER;
    
    -- variables para cálculos de pesos
    v_pesos_normales    NUMBER := 0;
    v_pesos_extras      NUMBER := 0;
    v_pesos_totales     NUMBER := 0;
    v_ano_proceso      NUMBER;
BEGIN
    -- sin fechas fijas
    v_ano_proceso := EXTRACT(YEAR FROM SYSDATE) - 1;

    -- recuperación de datos
    SELECT 
        c.nro_cliente, 
        c.numrun || '-' || c.dvrun,
        c.pnombre || ' ' || c.snombre || ' ' || c.appaterno || ' ' || c.apmaterno,
        tc.nombre_tipo_cliente,
        SUM(cc.monto_solicitado)
    INTO 
        v_nro_cliente, v_run_formateado, v_nombre_completo, v_tipo_cliente, v_monto_total_cred
    FROM cliente c
    JOIN tipo_cliente tc ON c.cod_tipo_cliente = tc.cod_tipo_cliente
    JOIN credito_cliente cc ON c.nro_cliente = cc.nro_cliente
    WHERE c.numrun = :b_run_cliente
    AND EXTRACT(YEAR FROM cc.fecha_otorga_cred) = v_ano_proceso
    GROUP BY c.nro_cliente, c.numrun, c.dvrun, c.pnombre, c.snombre, c.appaterno, c.apmaterno, tc.nombre_tipo_cliente;

    -- cálculos pl/sql
    v_pesos_normales := TRUNC(v_monto_total_cred / 100000) * 1200;

    IF v_tipo_cliente = 'Trabajadores independientes' THEN
        IF v_monto_total_cred < 1000000 THEN
            v_pesos_extras := TRUNC(v_monto_total_cred / 100000) * 100;
        ELSIF v_monto_total_cred BETWEEN 1000001 AND 3000000 THEN
            v_pesos_extras := TRUNC(v_monto_total_cred / 100000) * 300;
        ELSIF v_monto_total_cred > 3000000 THEN
            v_pesos_extras := TRUNC(v_monto_total_cred / 100000) * 550;
        END IF;
    END IF;

    v_pesos_totales := v_pesos_normales + v_pesos_extras;

    -- inserción de resultados
    INSERT INTO CLIENTE_TODOSUMA (
        NRO_CLIENTE, RUN_CLIENTE, NOMBRE_CLIENTE, TIPO_CLIENTE, MONTO_SOLIC_CREDITOS, MONTO_PESOS_TODOSUMA
    ) VALUES (
        v_nro_cliente, v_run_formateado, v_nombre_completo, v_tipo_cliente, v_monto_total_cred, v_pesos_totales
    );

    DBMS_OUTPUT.PUT_LINE('Procesado: ' || v_nombre_completo || ' | Año: ' || v_ano_proceso);
    COMMIT;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Aviso: No se encontraron créditos para el RUN ' || :b_run_cliente || ' en el año ' || v_ano_proceso);
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- Verificación de la tabla final 
SELECT * FROM CLIENTE_TODOSUMA;

----------------------------------------------------------------------------
-- CASO 2
-- CUOTA_CREDITO_CLIENTE
----------------------------------------------------------------------------

-- variables bind
VARIABLE b_solic NUMBER;
VARIABLE b_cant NUMBER;

-- permiso para mensajes en pantalla
SET SERVEROUTPUT ON;

-- SEBASTIAN QUINTANA (2001 - 2 cuotas)
EXEC :b_solic := 2001; 
EXEC :b_cant := 2;

DECLARE
    v_ultimo_nro      cuota_credito_cliente.nro_cuota%TYPE;
    v_ultima_fecha    cuota_credito_cliente.fecha_venc_cuota%TYPE;
    v_valor_original  cuota_credito_cliente.valor_cuota%TYPE;
    v_nom_credito     credito.nombre_credito%TYPE;
    v_nro_cliente     credito_cliente.nro_cliente%TYPE;
    v_tasa            NUMBER;
    v_valor_con_int   NUMBER;
    v_fecha_proyecta  DATE;
    v_cant_cred_ant   NUMBER;
    v_anio_ejecucion  NUMBER := EXTRACT(YEAR FROM SYSDATE);
BEGIN
    SELECT MAX(cu.nro_cuota), MAX(cu.fecha_venc_cuota), MAX(cu.valor_cuota), 
           MAX(cr.nombre_credito), MAX(cc.nro_cliente)
    INTO v_ultimo_nro, v_ultima_fecha, v_valor_original, v_nom_credito, v_nro_cliente
    FROM cuota_credito_cliente cu
    JOIN credito_cliente cc ON cu.nro_solic_credito = cc.nro_solic_credito
    JOIN credito cr ON cc.cod_credito = cr.cod_credito 
    WHERE cu.nro_solic_credito = :b_solic;

    -- cálculo de intereses en PL/SQL
    IF v_nom_credito LIKE '%Hipotecario%' THEN 
        IF :b_cant = 1 THEN v_tasa := 0; ELSE v_tasa := 0.005; END IF;
    ELSIF v_nom_credito LIKE '%Consumo%' THEN v_tasa := 0.01;
    ELSIF v_nom_credito LIKE '%Automotriz%' THEN v_tasa := 0.02;
    ELSE v_tasa := 0.01; END IF;

    v_valor_con_int := v_valor_original + (v_valor_original * v_tasa);

    FOR i IN 1..:b_cant LOOP
        v_fecha_proyecta := ADD_MONTHS(v_ultima_fecha, i);
        -- inserción con todos los campos
        INSERT INTO CUOTA_CREDITO_CLIENTE (
            nro_solic_credito, nro_cuota, fecha_venc_cuota, valor_cuota,
            fecha_pago_cuota, monto_pagado, saldo_por_pagar, cod_forma_pago
        ) VALUES (
            :b_solic, v_ultimo_nro + i, v_fecha_proyecta, v_valor_con_int,
            NULL, NULL, NULL, NULL
        );
    END LOOP;

    -- lógica de condonación dinámica
    SELECT COUNT(*) INTO v_cant_cred_ant FROM credito_cliente 
    WHERE nro_cliente = v_nro_cliente AND EXTRACT(YEAR FROM fecha_solic_cred) = v_anio_ejecucion - 1;

    IF v_cant_cred_ant > 1 THEN
        UPDATE CUOTA_CREDITO_CLIENTE SET fecha_pago_cuota = fecha_venc_cuota, monto_pagado = valor_cuota
        WHERE nro_solic_credito = :b_solic AND nro_cuota = v_ultimo_nro;
    END IF;
    COMMIT;
END;
/
-- SELECT 
SELECT nro_solic_credito, nro_cuota, TO_CHAR(fecha_venc_cuota, 'DD/MM/YYYY') as FECHA_VENC_CUOTA, 
       valor_cuota, TO_CHAR(fecha_pago_cuota, 'DD/MM/YYYY') as FECHA_PAGO_CUOTA, monto_pagado, 
       saldo_por_pagar, cod_forma_pago
FROM CUOTA_CREDITO_CLIENTE WHERE nro_solic_credito = 2001 AND nro_cuota BETWEEN 48 AND 50 ORDER BY nro_cuota;


-- =========================================================================
-- KAREN PRADENAS (3004 - 1 cuota)
EXEC :b_solic := 3004; 
EXEC :b_cant := 1;

DECLARE
    v_ultimo_nro cuota_credito_cliente.nro_cuota%TYPE;
    v_u_fecha DATE; v_val NUMBER; v_nom VARCHAR2(100); v_cli NUMBER;
    v_tasa NUMBER; v_v_final NUMBER; v_f_proyecta DATE; v_c_ant NUMBER;
    v_anio_ejecucion NUMBER := EXTRACT(YEAR FROM SYSDATE);
BEGIN
    SELECT MAX(cu.nro_cuota), MAX(cu.fecha_venc_cuota), MAX(cu.valor_cuota), MAX(cr.nombre_credito), MAX(cc.nro_cliente)
    INTO v_ultimo_nro, v_u_fecha, v_val, v_nom, v_cli FROM cuota_credito_cliente cu
    JOIN credito_cliente cc ON cu.nro_solic_credito = cc.nro_solic_credito
    JOIN credito cr ON cc.cod_credito = cr.cod_credito WHERE cu.nro_solic_credito = :b_solic;

    IF v_nom LIKE '%Hipotecario%' THEN IF :b_cant = 1 THEN v_tasa := 0; ELSE v_tasa := 0.005; END IF;
    ELSIF v_nom LIKE '%Consumo%' THEN v_tasa := 0.01;
    ELSIF v_nom LIKE '%Automotriz%' THEN v_tasa := 0.02; ELSE v_tasa := 0.01; END IF;

    v_v_final := v_val + (v_val * v_tasa);
    FOR i IN 1..:b_cant LOOP
        v_f_proyecta := ADD_MONTHS(v_u_fecha, i);
        INSERT INTO CUOTA_CREDITO_CLIENTE (nro_solic_credito, nro_cuota, fecha_venc_cuota, valor_cuota, fecha_pago_cuota, monto_pagado, saldo_por_pagar, cod_forma_pago) 
        VALUES (:b_solic, v_ultimo_nro + i, v_f_proyecta, v_v_final, NULL, NULL, NULL, NULL);
    END LOOP;

    SELECT COUNT(*) INTO v_c_ant FROM credito_cliente WHERE nro_cliente = v_cli AND EXTRACT(YEAR FROM fecha_solic_cred) = v_anio_ejecucion - 1;
    IF v_c_ant > 1 THEN
        UPDATE CUOTA_CREDITO_CLIENTE SET fecha_pago_cuota = fecha_venc_cuota, monto_pagado = valor_cuota WHERE nro_solic_credito = :b_solic AND nro_cuota = v_ultimo_nro;
    END IF;
    COMMIT;
END;
/
-- SELECT
SELECT nro_solic_credito, nro_cuota, TO_CHAR(fecha_venc_cuota, 'DD/MM/YYYY') as FECHA_VENC_CUOTA, 
       valor_cuota, TO_CHAR(fecha_pago_cuota, 'DD/MM/YYYY') as FECHA_PAGO_CUOTA, monto_pagado, 
       saldo_por_pagar, cod_forma_pago
FROM CUOTA_CREDITO_CLIENTE WHERE nro_solic_credito = 3004 AND nro_cuota BETWEEN 35 AND 37 ORDER BY nro_cuota;


-- =========================================================================
-- JULIAN ARRIAGADA (2004 - 1 cuota)
EXEC :b_solic := 2004; 
EXEC :b_cant := 1;

DECLARE
    v_ultimo_nro cuota_credito_cliente.nro_cuota%TYPE;
    v_u_fecha DATE; v_val NUMBER; v_nom VARCHAR2(100); v_cli NUMBER;
    v_tasa NUMBER; v_v_final NUMBER; v_f_proyecta DATE; v_c_ant NUMBER;
    v_anio_ejecucion NUMBER := EXTRACT(YEAR FROM SYSDATE);
BEGIN
    SELECT MAX(cu.nro_cuota), MAX(cu.fecha_venc_cuota), MAX(cu.valor_cuota), MAX(cr.nombre_credito), MAX(cc.nro_cliente)
    INTO v_ultimo_nro, v_u_fecha, v_val, v_nom, v_cli FROM cuota_credito_cliente cu
    JOIN credito_cliente cc ON cu.nro_solic_credito = cc.nro_solic_credito
    JOIN credito cr ON cc.cod_credito = cr.cod_credito WHERE cu.nro_solic_credito = :b_solic;

    IF v_nom LIKE '%Hipotecario%' THEN IF :b_cant = 1 THEN v_tasa := 0; ELSE v_tasa := 0.005; END IF;
    ELSIF v_nom LIKE '%Consumo%' THEN v_tasa := 0.01;
    ELSIF v_nom LIKE '%Automotriz%' THEN v_tasa := 0.02; ELSE v_tasa := 0.01; END IF;

    v_v_final := v_val + (v_val * v_tasa);
    FOR i IN 1..:b_cant LOOP
        v_f_proyecta := ADD_MONTHS(v_u_fecha, i);
        INSERT INTO CUOTA_CREDITO_CLIENTE (nro_solic_credito, nro_cuota, fecha_venc_cuota, valor_cuota, fecha_pago_cuota, monto_pagado, saldo_por_pagar, cod_forma_pago) 
        VALUES (:b_solic, v_ultimo_nro + i, v_f_proyecta, v_v_final, NULL, NULL, NULL, NULL);
    END LOOP;

    SELECT COUNT(*) INTO v_c_ant FROM credito_cliente WHERE nro_cliente = v_cli AND EXTRACT(YEAR FROM fecha_solic_cred) = v_anio_ejecucion - 1;
    IF v_c_ant > 1 THEN
        UPDATE CUOTA_CREDITO_CLIENTE SET fecha_pago_cuota = fecha_venc_cuota, monto_pagado = valor_cuota WHERE nro_solic_credito = :b_solic AND nro_cuota = v_ultimo_nro;
    END IF;
    COMMIT;
END;
/
-- SELECT
SELECT nro_solic_credito, nro_cuota, TO_CHAR(fecha_venc_cuota, 'DD/MM/YYYY') as FECHA_VENC_CUOTA, 
       valor_cuota, TO_CHAR(fecha_pago_cuota, 'DD/MM/YYYY') as FECHA_PAGO_CUOTA, monto_pagado, 
       saldo_por_pagar, cod_forma_pago
FROM CUOTA_CREDITO_CLIENTE WHERE nro_solic_credito = 2004 AND nro_cuota BETWEEN 17 AND 19 ORDER BY nro_cuota;