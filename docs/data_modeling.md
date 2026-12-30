# Documentação de Modelagem de Dados — NYC Yellow Taxi (2022)

Este documento descreve a arquitetura de dados, as regras de saneamento e o modelo dimensional (**Star Schema**) implementados no PostgreSQL (`nyc_taxi`) e consumidos no Power BI Desktop em modo **DirectQuery**.

---

## 1. Fluxo das Camadas de Dados (ELT)

O pipeline organiza os dados em quatro etapas lógicas dentro do banco de dados:

1. **Camada Raw (`raw_taxi_trips`):** Ingestão fiel dos arquivos `.parquet` referentes aos quatro primeiros meses de 2022 da NYC TLC via `COPY`, preservando os tipos originais e adicionando a coluna de linhagem `source_file`.
2. **Camada Staging (`stg_taxi_trips`):** Aplicação das regras de qualidade identificadas na auditoria (`01_audit.sql`), removendo registros corrompidos ou fora do escopo temporal e padronizando tipagens (`02_staging.sql`).
3. **Camada Analytics / Data Mart (`Star Schema` + `vw_fact_trips`):** Modelagem dimensional otimizada para agregações analíticas (`03_star_schema.sql`), expondo a view semântica `vw_fact_trips` com métricas pré-calculadas para o Power BI.
4. **Enriquecimento Geográfico (`04_update_zones.sql`):** Carga do catálogo oficial `docs/taxi_zone_lookup.csv` via tabela temporária (`tmp_zones`) para popular `zone_label` e `borough` nas dimensões de embarque e desembarque.

---

## 2. Diagrama do Modelo Dimensional (Power BI Model View)

![Modelo Estrela no Power BI Desktop](data_model.png)

---

## 3. Decisões Arquiteturais

### Grão da Tabela Fato (`fact_trips`)

* **Granularidade:** Cada linha na `fact_trips` representa **uma corrida individual válida** realizada por um táxi amarelo em Nova York durante os primeiros 4 meses do ano de 2022.
* **Justificativa:** Manter o grão atômico (sem pré-agregação) permite calcular métricas derivadas com precisão — como ticket médio, receita por milha, duração média de viagem e percentual de gorjeta sobre pagamentos no cartão — sob qualquer corte temporal ou geográfico.

### Camada Semântica (`vw_fact_trips`) para DirectQuery

* No Power BI Desktop, a entidade **`fact_trips`** consome a view **`vw_fact_trips`** criada no PostgreSQL (`03_star_schema.sql`).
* **Justificativa:** Como o relatório opera em **DirectQuery** sobre dezenas de milhões de linhas, delegar os cálculos de linha (`hora_embarque` e `duracao_minutos`) ao motor do PostgreSQL evita colunas calculadas pesadas no Power Query ou DAX e acelera a renderização dos visuais.

### Por que Star Schema?

* **Desempenho em DirectQuery:** O modelo estrela minimiza a quantidade de `JOIN`s necessários por visual (no máximo 1 salto entre fato e dimensão), evitando a latência típica de cadeias normalizadas (*Snowflake*).

---

## 4. Dicionário de Dados

### `fact_trips` / `vw_fact_trips` (Tabela Fato e View Semântica)

| Coluna | Tipo | Descrição |
| :--- | :--- | :--- |
| `trip_id` | `BIGINT` (PK) | Identificador único surrogate da corrida no Data Mart. |
| `pickup_date_key` | `INT` (FK) | Chave substituta da data de embarque (`YYYYMMDD`), ligada a `dim_date`. |
| `pickup_zone_key` | `INT` (FK) | Código da zona TLC de embarque, ligado a `dim_pickup_zone`. |
| `dropoff_zone_key` | `INT` (FK) | Código da zona TLC de desembarque, ligado a `dim_dropoff_zone`. |
| `payment_type_key` | `INT` (FK) | Código do método de pagamento, ligado a `dim_payment_type`. |
| `pickup_datetime` | `TIMESTAMP` | Data e hora exatas do início do taxímetro. |
| `dropoff_datetime` | `TIMESTAMP` | Data e hora exatas do encerramento do taxímetro. |
| `hora_embarque` | `INT` | Hora inteira do embarque (`0` a `23`), derivada na view `vw_fact_trips`. |
| `duracao_minutos` | `NUMERIC` | Duração da corrida em minutos (`(dropoff - pickup) / 60`), derivada na view `vw_fact_trips`. |
| `passenger_count` | `INT` | Quantidade de passageiros informada pelo motorista. |
| `trip_distance` | `NUMERIC` | Distância percorrida em milhas registrada pelo taxímetro. |
| `fare_amount` | `NUMERIC` | Tarifa base calculada pelo taxímetro (tempo + distância) em USD. |
| `tip_amount` | `NUMERIC` | Valor da gorjeta em USD (registrado automaticamente apenas em cartão). |
| `tolls_amount` | `NUMERIC` | Total de pedágios pagos durante o trajeto em USD. |
| `congestion_surcharge` | `NUMERIC` | Taxa estadual de congestionamento de NY em USD. |
| `airport_fee` | `NUMERIC` | Taxa adicional para embarques nos aeroportos LaGuardia e JFK em USD. |
| `total_amount` | `NUMERIC` | Valor total cobrado do passageiro em USD (exclui gorjetas em dinheiro). |

### Dimensões

* **`dim_date`:** Calendário completo cobrindo o exercício de 2022 (`date_key` no formato `YYYYMMDD`), contendo atributos de mês, dia da semana e indicador de fim de semana (`is_weekend`) para análises de sazonalidade e padrões de pico.
* **`dim_pickup_zone` / `dim_dropoff_zone`:** Catálogo das 265 zonas oficiais da NYC TLC (`zone_key`), enriquecido na Etapa 4 do pipeline com o nome da localidade (`zone_label`) e o distrito administrativo (`borough`: *Manhattan, Queens, Brooklyn, Bronx, Staten Island, EWR*).
* **`dim_payment_type`:** Domínio descritivo dos meios de pagamento (`1 = Credit card`, `2 = Cash`, `3 = No charge`, `4 = Dispute`, `5 = Unknown`, `6 = Voided trip`).

---

## 5. Regras de Saneamento Aplicadas (`Raw` $\rightarrow$ `Staging`)

Antes de popular o modelo estrela, a camada `stg_taxi_trips` aplica os seguintes filtros de integridade validados na etapa de auditoria:

* **Consistência Temporal:** Exclusão de registros com `tpep_pickup_datetime` fora do ano de 2022 (ruídos históricos/futuros presentes nos arquivos originais da TLC) e corridas onde `dropoff_datetime <= pickup_datetime`.
* **Consistência Financeira:** Remoção de corridas com `fare_amount <= 0` ou `total_amount <= 0` (estornos, testes de taxímetro ou registros corrompidos).
* **Consistência Operacional:** Filtro de distâncias inválidas (`trip_distance <= 0`) e tratamento de nulos em campos categóricos para garantir integridade referencial com as chaves das dimensões.
