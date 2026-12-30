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

4. Comparação Operacional: Manhattan vs. Aeroportos

A matriz cruza a **distribuição horária das corridas ao longo da semana** (% por dia) com a **rentabilidade por minuto** (escala de cor), evidenciando dois perfis distintos de operação:

* **Manhattan (Alta Rotatividade Urbana):** Concentra o volume no horário comercial dos dias úteis e estende a demanda para as madrugadas de sexta e sábado. As corridas são curtas e frequentes, mantendo a rentabilidade por minuto estável ao longo do dia, mas sujeita à perda de eficiência nos horários de maior congestionamento.
* **Aeroportos — JFK e LaGuardia (Demanda por Janelas de Voo):** Apresenta baixo volume matinal, crescendo a partir do meio-dia até o fim da noite, com destaque no final de semana. Como os trajetos são longos e contam com tarifas fixas/adicionais de aeroporto, entregam maior rentabilidade por minuto — especialmente nas faixas noturnas de trânsito livre.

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
         └──► 03_star_schema.sql (Tabela de Fato e Dimensões)
                   │
                   ▼  (DirectQuery + DAX)
        [Power BI Desktop Report]
