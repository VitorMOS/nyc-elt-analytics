-- Garante idempotência recriando o resumo da auditoria
DROP TABLE IF EXISTS audit_raw_summary;

CREATE TABLE audit_raw_summary AS
SELECT
    source_file,
    SUBSTRING(source_file FROM '2022-(\d{2})')::INT AS mes_arquivo,
    COUNT(*) AS total_registros,

    -- Datas fora de 2022 ou invertidas
    COUNT(*) FILTER (
        WHERE EXTRACT(YEAR FROM tpep_pickup_datetime)::INT <> 2022
    ) AS fora_de_2022,
    COUNT(*) FILTER (
        WHERE tpep_dropoff_datetime <= tpep_pickup_datetime
    ) AS dropoff_menor_igual_pickup,

    -- Nulos em colunas críticas
    COUNT(*) FILTER (
        WHERE tpep_pickup_datetime IS NULL
           OR tpep_dropoff_datetime IS NULL
           OR pulocationid IS NULL
           OR dolocationid IS NULL
           OR fare_amount IS NULL
           OR total_amount IS NULL
    ) AS nulos_criticos,

    -- Tarifas e distâncias inválidas
    COUNT(*) FILTER (WHERE trip_distance <= 0 OR trip_distance > 500) AS distancia_invalida,
    COUNT(*) FILTER (WHERE fare_amount <= 0 OR total_amount <= 0) AS tarifa_nao_positiva,

    -- Colunas contingenciais (apenas monitoramento, não serão descartadas)
    COUNT(*) FILTER (WHERE passenger_count IS NULL OR passenger_count <= 0) AS passageiros_ausentes,
    COUNT(*) FILTER (WHERE ratecodeid IS NULL) AS ratecode_nulo,

    NOW() AS data_auditoria
FROM raw_taxi_trips
GROUP BY source_file
ORDER BY mes_arquivo;