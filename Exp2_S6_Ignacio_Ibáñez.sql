--Caso 1: Recaudaciones
CREATE TABLE RECAUDACION_BONOS_MEDICOS AS
SELECT
    m.rut_med || '-' || m.dv_run AS RUT_MEDICO,
    m.pnombre || ' ' || m.apaterno || ' ' || m.amaterno AS NOMBRE_MEDICO,
    SUM(b.costo) AS TOTAL_RECAUDADO,
    u.nombre AS UNIDAD_MEDICA
FROM
    MEDICO m
    JOIN BONO_CONSULTA b ON m.rut_med = b.rut_med
    JOIN UNIDAD_CONSULTA u ON m.uni_id = u.uni_id
WHERE 
    --Se consideran solo los bonos del año anterior al actual
    EXTRACT(YEAR FROM b.fecha_bono) = EXTRACT(YEAR FROM SYSDATE) - 1
    --Se excluyen cargos directivos
    AND m.car_id NOT IN (
        SELECT car_id 
        FROM CARGO 
        WHERE nombre IN ('Presidente Junta mÃ©dica', 'Psiquiatra', 'Director MÃ©dico')
    )
GROUP BY
    m.rut_med,
    m.dv_run,
    m.pnombre,
    m.apaterno,
    m.amaterno,
    u.nombre
ORDER BY
    TOTAL_RECAUDADO ASC;
    
COMMIT;

--SELECT * FROM RECAUDACION_BONOS_MEDICOS;

--Caso 2: Pérdidas por Especialidad
SELECT
    e.nombre AS ESPECIALIDAD,
    COUNT(bonos_np.id_bono) AS CANTIDAD_BONOS,
    SUM(bonos_np.costo) AS MONTO_PERDIDA,
    MIN(bonos_np.fecha_bono) AS FECHA_BONO,
    CASE
        WHEN EXTRACT(YEAR FROM MIN(bonos_np.fecha_bono))
             >= EXTRACT(YEAR FROM SYSDATE) - 1
        THEN 'COBRABLE'
        ELSE 'INCOBRABLE'
    END AS ESTADO_DE_COBRO
FROM
    --Subconsulta con operador SET (MINUS)
    (
        SELECT id_bono, costo, fecha_bono, esp_id
        FROM BONO_CONSULTA
        MINUS
        SELECT b.id_bono, b.costo, b.fecha_bono, b.esp_id
        FROM BONO_CONSULTA b
        JOIN PAGOS p ON b.id_bono = p.id_bono
    ) bonos_np
    JOIN ESPECIALIDAD_MEDICA e ON bonos_np.esp_id = e.esp_id
GROUP BY
    e.nombre
ORDER BY
    CANTIDAD_BONOS ASC,
    MONTO_PERDIDA DESC;
    
    
--Caso 3: Proyección Presupuestaria
INSERT INTO CANT_BONOS_PACIENTES_ANNIO
    (ANNIO_CALCULO, PAC_RUN, DV_RUN, EDAD,
     CANTIDAD_BONOS, MONTO_TOTAL_BONOS, SISTEMA_SALUD)
SELECT
    EXTRACT(YEAR FROM SYSDATE) AS ANNIO_CALCULO,
    p.pac_run AS PAC_RUN,
    p.dv_run AS DV_RUN,
    ROUND(MONTHS_BETWEEN(SYSDATE, p.fecha_nacimiento) / 12) AS EDAD,
    COUNT(b.id_bono) AS CANTIDAD_BONOS,
    NVL(SUM(b.costo), 0) AS MONTO_TOTAL_BONOS,
    ss.descripcion AS SISTEMA_SALUD
FROM
    PACIENTE p
    LEFT JOIN BONO_CONSULTA b
        ON  p.pac_run = b.pac_run
        AND EXTRACT(YEAR FROM b.fecha_bono) = EXTRACT(YEAR FROM SYSDATE) - 1
    JOIN SALUD s         ON p.sal_id = s.sal_id
    JOIN SISTEMA_SALUD ss ON s.tipo_sal_id = ss.tipo_sal_id
WHERE
    ss.tipo_sal_id IN ('F', 'P', 'FA')
GROUP BY
    p.pac_run,
    p.dv_run,
    p.fecha_nacimiento,
    ss.descripcion
HAVING
    --Recuento de bonos no supera el promedio del año anterior (subconsulta)
    COUNT(b.id_bono) <= (
        SELECT ROUND(AVG(total_pac))
        FROM (
            SELECT COUNT(id_bono) AS total_pac
            FROM BONO_CONSULTA
            WHERE EXTRACT(YEAR FROM fecha_bono) = EXTRACT(YEAR FROM SYSDATE) - 1
            GROUP BY pac_run
        )
    )
ORDER BY
    MONTO_TOTAL_BONOS ASC,
    EDAD DESC;
    
COMMIT;

/*
SELECT * FROM CANT_BONOS_PACIENTES_ANNIO
ORDER BY MONTO_TOTAL_BONOS ASC, EDAD DESC;
*/