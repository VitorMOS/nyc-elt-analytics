# 🚕 NYC Yellow Taxi Analytics (2022) — Pipeline ELT End-to-End & BI

Projeto completo de Engenharia e Análise de Dados construído sobre a base pública da **NYC Taxi & Limousine Commission (TLC)**. O projeto abrange desde a ingestão e auditoria de milhões de registros em arquivos Parquet até a modelagem dimensional (**Star Schema**) em **PostgreSQL** e a construção de um dashboard executivo interativo em **Power BI (DirectQuery)**.

---

## 📊 Visão Geral do Dashboard

### Página 1 — Panorama Operacional e Gargalos de Mobilidade

![Panorama dos táxis amarelos de NYC em 2022](dashboard/page1_overview.png)

### Página 2 — Eficiência Financeira, Rotas e Ritmo Semanal

![Eficiência Financeira, Rotas e Ritmo Semanal](dashboard/page2_financial.png)

---

## 💡 Principais Insights de Negócio

1. **Recuperação Pós-Inverno e Adoção Digital (Jan – Abr 2022):**
   * O volume de corridas validadas atingiu **12,46 milhões**, gerando **$252,65 milhões** em receita bruta, com ticket médio de **$20,28** e duração média de **16,12 minutos**.
   * A demanda saltou **47,5%** entre janeiro (`2,42M`) e março (`3,57M`), acompanhando a retomada da mobilidade urbana em Nova York.
   * **77,13%** dos pagamentos foram realizados via cartão de crédito, registrando uma gorjeta média de **23,82%** sobre o valor da corrida.

2. **O Gargalo de Velocidade no Horário Comercial:**
   * A velocidade média da frota atinge **36,6 km/h** às 5h da manhã, mas despenca para **17,2 km/h** às 15h — justamente na janela que antecede o pico máximo de demanda às 18h (**0,91M** viagens acumuladas).

3. **O Paradoxo Ticket vs. Rentabilidade por Minuto (`Receita/min`):**
   * Entre as 15 rotas mais movimentadas, trajetos curtos e fluidos dentro do mesmo distrito entregam maior retorno por tempo ocupado: **Upper West Side South → North** (`1,40 km`, ticket `$10,72`) gera **$1,77/min**.
   * Em contrapartida, rotas mais longas em direção ao centro financeiro — como **Upper East Side North → Midtown Center** (`3,18 km`, ticket `$16,24`) — caem para **$1,14/min** devido ao congestionamento.

4. **Assimetria Temporal: Manhattan vs. Aeroportos:**
   * **Manhattan (Pulso Corporativo e Vida Noturna):** Concentra **15,32% a 15,86%** das corridas diárias às 18h nos dias úteis e apresenta forte pico na madrugada de fim de semana (**8,94%** às 00h de sábado e **10,41%** às 00h de domingo), retraindo cedo no domingo à noite (**6,28%** às 22h).
   * **Aeroportos (JFK, LaGuardia e Newark):** Operam em ritmo invertido, com baixa atividade na madrugada e pico semanal concentrado no retorno de viagens aos domingos à noite (**14,33%** às 20h e **15,36%** às 22h) e na madrugada de segunda-feira (**9,62%** às 00h).

---

## 🏗️ Arquitetura da Solução

```text
[NYC TLC Parquet Files]
         │
         ▼  (Python: pyarrow + pandas + psycopg2)
[PostgreSQL: raw_taxi_trips]
         │
         ├──► 01_audit.sql       (Verificação de nulos, outliers e consistência de datas)
         ├──► 02_staging.sql     (Filtragem de viagens inválidas e padronização)
         └──► 03_star_schema.sql (Carga idempotente em Fato e Dimensões)
                   │
                   ▼  (DirectQuery + DAX)
        [Power BI Desktop Report]
