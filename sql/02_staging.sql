CREATE TABLE IF NOT EXISTS stg_taxi_trips (
    trip_id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pickup_datetime         TIMESTAMP NOT NULL,
    dropoff_datetime        TIMESTAMP NOT NULL,
    pickup_date_key         INTEGER NOT NULL,
    dropoff_date_key        INTEGER NOT NULL,
    pickup_hour             SMALLINT NOT NULL,
    passenger_count         SMALLINT,
    trip_distance           NUMERIC(8, 2) NOT NULL,
    trip_duration_minutes   NUMERIC(8, 2) NOT NULL,
    rate_code_id            SMALLINT NOT NULL,
    pickup_zone_id          INTEGER NOT NULL,
    dropoff_zone_id         INTEGER NOT NULL,
    payment_type_id         SMALLINT NOT NULL,
    fare_amount             NUMERIC(10, 2) NOT NULL,
    tip_amount              NUMERIC(10, 2) NOT NULL,
    tolls_amount            NUMERIC(10, 2) NOT NULL,
    congestion_surcharge    NUMERIC(10, 2) NOT NULL,
    airport_fee             NUMERIC(10, 2) NOT NULL,
    other_charges           NUMERIC(10, 2) NOT NULL, -- Agrupa extra + mta_tax + improvement_surcharge
    total_amount            NUMERIC(10, 2) NOT NULL
);

-- Limpa a staging antes de recarregar (Idempotência)
TRUNCATE TABLE stg_taxi_trips RESTART IDENTITY;

WITH dados_deduplicados AS (
    SELECT
        tpep_pickup_datetime,
        tpep_dropoff_datetime,
        passenger_count,
        trip_distance,
        ratecodeid,
        pulocationid,
        dolocationid,
        payment_type,
        fare_amount,
        extra,
        mta_tax,
        tip_amount,
        tolls_amount,
        improvement_surcharge,
        congestion_surcharge,
        airport_fee,
        total_amount,
        ROW_NUMBER() OVER (
            PARTITION BY
                tpep_pickup_datetime,
                tpep_dropoff_datetime,
                pulocationid,
                dolocationid,
                trip_distance,
                total_amount
            ORDER BY source_file
        ) AS rn
    FROM raw_taxi_trips
    WHERE
        -- Regras Nível 1: Filtro de colunas críticas
        tpep_pickup_datetime >= '2022-01-01 00:00:00'
        AND tpep_pickup_datetime <  '2023-01-01 00:00:00'
        AND tpep_dropoff_datetime > tpep_pickup_datetime
        AND EXTRACT(EPOCH FROM (tpep_dropoff_datetime - tpep_pickup_datetime)) <= 86400
        AND trip_distance > 0 AND trip_distance <= 500
        AND fare_amount > 0 AND total_amount > 0
        AND COALESCE(tip_amount, 0) >= 0
        AND COALESCE(tolls_amount, 0) >= 0
)
INSERT INTO stg_taxi_trips (
    pickup_datetime, dropoff_datetime, pickup_date_key, dropoff_date_key,
    pickup_hour, passenger_count, trip_distance, trip_duration_minutes,
    rate_code_id, pickup_zone_id, dropoff_zone_id, payment_type_id,
    fare_amount, tip_amount, tolls_amount, congestion_surcharge,
    airport_fee, other_charges, total_amount
)
SELECT
    tpep_pickup_datetime,
    tpep_dropoff_datetime,
    TO_CHAR(tpep_pickup_datetime, 'YYYYMMDD')::INTEGER,
    TO_CHAR(tpep_dropoff_datetime, 'YYYYMMDD')::INTEGER,
    EXTRACT(HOUR FROM tpep_pickup_datetime)::SMALLINT,

    -- Regras Nível 2: Tratamento de colunas contingenciais
    CASE WHEN passenger_count BETWEEN 1 AND 9 THEN passenger_count::SMALLINT ELSE NULL END,
    ROUND(trip_distance::NUMERIC, 2),
    ROUND((EXTRACT(EPOCH FROM (tpep_dropoff_datetime - tpep_pickup_datetime)) / 60.0)::NUMERIC, 2),
    CASE WHEN ratecodeid BETWEEN 1 AND 6 THEN ratecodeid::SMALLINT ELSE 99 END,
    CASE WHEN pulocationid BETWEEN 1 AND 265 THEN pulocationid ELSE 264 END,
    CASE WHEN dolocationid BETWEEN 1 AND 265 THEN dolocationid ELSE 264 END,
    CASE WHEN payment_type BETWEEN 1 AND 6 THEN payment_type::SMALLINT ELSE 5 END,

    -- Padronização monetária
    ROUND(fare_amount::NUMERIC, 2),
    ROUND(COALESCE(tip_amount, 0)::NUMERIC, 2),
    ROUND(COALESCE(tolls_amount, 0)::NUMERIC, 2),
    ROUND(COALESCE(congestion_surcharge, 0)::NUMERIC, 2),
    ROUND(COALESCE(airport_fee, 0)::NUMERIC, 2),
    ROUND((COALESCE(extra, 0) + COALESCE(mta_tax, 0) + COALESCE(improvement_surcharge, 0))::NUMERIC, 2),
    ROUND(total_amount::NUMERIC, 2)
FROM dados_deduplicados
WHERE rn = 1;