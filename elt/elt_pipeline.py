import io
import logging
import os
import time
from pathlib import Path

import pandas as pd
import psycopg2
from dotenv import load_dotenv
from psycopg2 import sql
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT


# Resolve a raiz do repositório independentemente de onde o script for chamado
BASE_DIR = Path(__file__).resolve().parent.parent

# Carrega variáveis de ambiente do arquivo .env na raiz
load_dotenv(BASE_DIR / ".env")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
    handlers=[
        logging.FileHandler(BASE_DIR / "pipeline.log", encoding="utf-8"),
        logging.StreamHandler()
    ]
)

DB_CONFIG = {
    "host": os.environ["DB_HOST"],
    "port": int(os.environ["DB_PORT"]),
    "dbname": os.environ["DB_NAME"],
    "user": os.environ["DB_USER"],
    "password": os.environ["DB_PASSWORD"],
}

PASTA_PARQUET = BASE_DIR / "data"
ARQUIVO_ZONAS_CSV = BASE_DIR / "docs" / "taxi_zone_lookup.csv"
SQL_UPDATE_ZONAS = BASE_DIR / "sql" / "04_update_zones.sql"

ETAPAS_SQL = [
    ("Etapa 1: Auditoria de Qualidade (Raw)", BASE_DIR / "sql" / "01_audit.sql"),
    ("Etapa 2: Limpeza e Tipagem (Staging)", BASE_DIR / "sql" / "02_staging.sql"),
    ("Etapa 3: Carga do Star Schema (Data Mart)", BASE_DIR / "sql" / "03_star_schema.sql"),
]

DDL_RAW_TABLE = """
CREATE TABLE IF NOT EXISTS raw_taxi_trips (
    vendorid              INTEGER,
    tpep_pickup_datetime  TIMESTAMP,
    tpep_dropoff_datetime TIMESTAMP,
    passenger_count       DOUBLE PRECISION,
    trip_distance         DOUBLE PRECISION,
    ratecodeid            DOUBLE PRECISION,
    store_and_fwd_flag    VARCHAR,
    pulocationid          INTEGER,
    dolocationid          INTEGER,
    payment_type          INTEGER,
    fare_amount           DOUBLE PRECISION,
    extra                 DOUBLE PRECISION,
    mta_tax               DOUBLE PRECISION,
    tip_amount            DOUBLE PRECISION,
    tolls_amount          DOUBLE PRECISION,
    improvement_surcharge DOUBLE PRECISION,
    total_amount          DOUBLE PRECISION,
    congestion_surcharge  DOUBLE PRECISION,
    airport_fee           DOUBLE PRECISION,
    source_file           VARCHAR
);
"""

COLUNAS_RAW = [
    "vendorid", "tpep_pickup_datetime", "tpep_dropoff_datetime",
    "passenger_count", "trip_distance", "ratecodeid", "store_and_fwd_flag",
    "pulocationid", "dolocationid", "payment_type", "fare_amount", "extra",
    "mta_tax", "tip_amount", "tolls_amount", "improvement_surcharge",
    "total_amount", "congestion_surcharge", "airport_fee", "source_file"
]


def etapa_extract_load(cursor, conn):
    """Lê os arquivos Parquet locais e carrega na raw_taxi_trips sem duplicar arquivos já carregados."""
    logging.info("Executando Etapa 0: Extract & Load dos arquivos Parquet...")
    cursor.execute(DDL_RAW_TABLE)
    conn.commit()

    arquivos = sorted(PASTA_PARQUET.glob("*.parquet"))
    if not arquivos:
        logging.warning(f"Nenhum arquivo .parquet encontrado em '{PASTA_PARQUET}'.")
        return

    for caminho_arquivo in arquivos:
        nome_arquivo = caminho_arquivo.name

        cursor.execute(
            "SELECT 1 FROM raw_taxi_trips WHERE source_file = %s LIMIT 1;",
            (nome_arquivo,)
        )
        if cursor.fetchone():
            logging.info(f"Arquivo '{nome_arquivo}' já existe na raw_taxi_trips. Pulando carga.")
            continue

        inicio_arq = time.time()
        df = pd.read_parquet(caminho_arquivo)

        df.columns = [col.lower() for col in df.columns]
        df["source_file"] = nome_arquivo

        for col in COLUNAS_RAW:
            if col not in df.columns:
                df[col] = None
        df = df[COLUNAS_RAW]

        for col_int in ["vendorid", "pulocationid", "dolocationid", "payment_type"]:
            df[col_int] = df[col_int].astype("Int64")

        buffer = io.StringIO()
        df.to_csv(buffer, index=False, header=False)
        buffer.seek(0)

        sql_copy = f"COPY raw_taxi_trips ({', '.join(COLUNAS_RAW)}) FROM STDIN WITH (FORMAT CSV, NULL '')"
        cursor.copy_expert(sql_copy, buffer)
        conn.commit()

        duracao = round(time.time() - inicio_arq, 2)
        logging.info(f"Carregado '{nome_arquivo}' ({len(df):,} linhas) em {duracao}s.")


def etapa_atualizar_zonas(cursor, conn):
    """Carrega taxi_zone_lookup.csv em tabela temporária e atualiza as dimensões de zona."""
    logging.info("Executando Etapa 4: Atualização de Zonas e Boroughs (04_update_zones.sql)...")
    inicio_etapa = time.time()

    cursor.execute("""
        DROP TABLE IF EXISTS tmp_zones;
        CREATE TEMP TABLE tmp_zones (
            location_id  INT,
            borough      TEXT,
            zone         TEXT,
            service_zone TEXT
        );
    """)

    with open(ARQUIVO_ZONAS_CSV, "r", encoding="utf-8") as csv_file:
        cursor.copy_expert(
            "COPY tmp_zones FROM STDIN WITH (FORMAT csv, HEADER true)",
            csv_file
        )

    with open(SQL_UPDATE_ZONAS, "r", encoding="utf-8") as sql_file:
        cursor.execute(sql_file.read())

    conn.commit()
    duracao = round(time.time() - inicio_etapa, 2)
    logging.info(f"Sucesso na Etapa 4: Atualização de Zonas em {duracao}s.")


def executar_pipeline():
    logging.info("=== INICIANDO PIPELINE ELT COMPLETO - NYC TAXI 2022 ===")
    inicio_total = time.time()
    conn = None
    cursor = None

    try:
        conn = psycopg2.connect(**DB_CONFIG)
        cursor = conn.cursor()

        # 1. Extract & Load (Parquet -> Postgres Raw)
        etapa_extract_load(cursor, conn)

        # 2. Transform (Raw -> Audit -> Staging -> Star Schema)
        for nome_etapa, caminho_sql in ETAPAS_SQL:
            logging.info(f"Executando {nome_etapa} ({caminho_sql.name})...")
            inicio_etapa = time.time()

            with open(caminho_sql, "r", encoding="utf-8") as arquivo:
                cursor.execute(arquivo.read())
            conn.commit()

            duracao = round(time.time() - inicio_etapa, 2)
            logging.info(f"Sucesso na {nome_etapa} em {duracao}s.")

        # 3. Enriquecimento das Dimensões de Zona (CSV -> tmp_zones -> dim_pickup/dropoff)
        etapa_atualizar_zonas(cursor, conn)

        tempo_total = round(time.time() - inicio_total, 2)
        logging.info(f"=== PIPELINE CONCLUÍDO COM SUCESSO EM {tempo_total}s ===")

    except Exception as erro:
        if conn:
            conn.rollback()
        logging.error(f"Falha no pipeline: {erro}")
        raise

    finally:
        if cursor:
            cursor.close()
        if conn:
            conn.close()


if __name__ == "__main__":
    executar_pipeline()