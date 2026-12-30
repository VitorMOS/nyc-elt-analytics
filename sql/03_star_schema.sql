-- 1. Dimensão Data
CREATE TABLE IF NOT EXISTS dim_date (
    date_key     INTEGER PRIMARY KEY,
    full_date    DATE NOT NULL,
    year         SMALLINT NOT NULL,
    quarter      SMALLINT NOT NULL,
    month        SMALLINT NOT NULL,
    month_name   VARCHAR(15) NOT NULL,
    day_of_week  SMALLINT NOT NULL,
    day_name     VARCHAR(15) NOT NULL,
    is_weekend   BOOLEAN NOT NULL
);

INSERT INTO dim_date
SELECT
    TO_CHAR(d, 'YYYYMMDD')::INTEGER,
    d::DATE,
    EXTRACT(YEAR FROM d)::SMALLINT,
    EXTRACT(QUARTER FROM d)::SMALLINT,
    EXTRACT(MONTH FROM d)::SMALLINT,
    TRIM(TO_CHAR(d, 'Month')),
    EXTRACT(ISODOW FROM d)::SMALLINT,
    TRIM(TO_CHAR(d, 'Day')),
    (EXTRACT(ISODOW FROM d) IN (6, 7))
FROM generate_series('2022-01-01'::DATE, '2023-01-02'::DATE, '1 day'::INTERVAL) AS d
ON CONFLICT (date_key) DO NOTHING;

-- 2. Dimensões de Zona (Pickup e Dropoff)
CREATE TABLE IF NOT EXISTS dim_pickup_zone (
    zone_key     INTEGER PRIMARY KEY,
    zone_label   VARCHAR(50) NOT NULL
);

CREATE TABLE IF NOT EXISTS dim_dropoff_zone (
    zone_key     INTEGER PRIMARY KEY,
    zone_label   VARCHAR(50) NOT NULL
);

INSERT INTO dim_pickup_zone
SELECT
    id,
    CASE
        WHEN id = 264 THEN 'Unknown'
        WHEN id = 265 THEN 'Outside of NYC'
        ELSE 'TLC Zone ' || id
    END
FROM generate_series(1, 265) AS id
ON CONFLICT (zone_key) DO NOTHING;

INSERT INTO dim_dropoff_zone
SELECT * FROM dim_pickup_zone
ON CONFLICT (zone_key) DO NOTHING;

-- 3. Dimensão Tipo de Pagamento
CREATE TABLE IF NOT EXISTS dim_payment_type (
    payment_type_key     SMALLINT PRIMARY KEY,
    payment_description  VARCHAR(30) NOT NULL
);

INSERT INTO dim_payment_type VALUES
    (1, 'Credit card'),
    (2, 'Cash'),
    (3, 'No charge'),
    (4, 'Dispute'),
    (5, 'Unknown'),
    (6, 'Voided trip')
ON CONFLICT (payment_type_key) DO NOTHING;

-- 4. Tabela Fato (Grão: 1 viagem válida por linha)
CREATE TABLE IF NOT EXISTS fact_trips (
    trip_id                 BIGINT PRIMARY KEY,
    pickup_date_key         INTEGER NOT NULL REFERENCES dim_date(date_key),
    dropoff_date_key        INTEGER NOT NULL REFERENCES dim_date(date_key),
    pickup_zone_key         INTEGER NOT NULL REFERENCES dim_pickup_zone(zone_key),
    dropoff_zone_key        INTEGER NOT NULL REFERENCES dim_dropoff_zone(zone_key),
    payment_type_key        SMALLINT NOT NULL REFERENCES dim_payment_type(payment_type_key),
    rate_code_id            SMALLINT NOT NULL,
    pickup_datetime         TIMESTAMP NOT NULL,
    dropoff_datetime        TIMESTAMP NOT NULL,
    pickup_hour             SMALLINT NOT NULL,
    passenger_count         SMALLINT,
    trip_distance           NUMERIC(8, 2) NOT NULL,
    trip_duration_minutes   NUMERIC(8, 2) NOT NULL,
    fare_amount             NUMERIC(10, 2) NOT NULL,
    tip_amount              NUMERIC(10, 2) NOT NULL,
    tolls_amount            NUMERIC(10, 2) NOT NULL,
    congestion_surcharge    NUMERIC(10, 2) NOT NULL,
    airport_fee             NUMERIC(10, 2) NOT NULL,
    other_charges           NUMERIC(10, 2) NOT NULL,
    total_amount            NUMERIC(10, 2) NOT NULL
);

-- Carga idempotente da Fato
TRUNCATE TABLE fact_trips;

INSERT INTO fact_trips
SELECT
    trip_id, pickup_date_key, dropoff_date_key, pickup_zone_id, dropoff_zone_id,
    payment_type_id, rate_code_id, pickup_datetime, dropoff_datetime, pickup_hour,
    passenger_count, trip_distance, trip_duration_minutes, fare_amount,
    tip_amount, tolls_amount, congestion_surcharge, airport_fee,
    other_charges, total_amount
FROM stg_taxi_trips;

-- Índices nas chaves estrangeiras para acelerar consultas de BI
CREATE INDEX IF NOT EXISTS idx_fact_pickup_date  ON fact_trips(pickup_date_key);
CREATE INDEX IF NOT EXISTS idx_fact_pickup_zone  ON fact_trips(pickup_zone_key);
CREATE INDEX IF NOT EXISTS idx_fact_dropoff_zone ON fact_trips(dropoff_zone_key);
CREATE INDEX IF NOT EXISTS idx_fact_payment_type ON fact_trips(payment_type_key);