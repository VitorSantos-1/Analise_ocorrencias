# Guia Completo — Dashboard CPD (Análise de Ocorrências & SLA)

Este documento reúne todos os **fundos Full HD (1920×1080)**, os **5 cards modernos**, o **tema laranja personalizado**, os **filtros globais sincronizados** e todas as **colunas calculadas e medidas DAX** já aplicadas no arquivo pronto [`Analise de ocorrência - Dashboard Completo.pbit`](../Analise%20de%20ocorr%C3%AAncia%20-%20Dashboard%20Completo.pbit).

---

## 1. Arquivos Entregues

| Arquivo | Descrição |
|---|---|
| `Analise de ocorrência - Dashboard Completo.pbit` | **Template Power BI completo** (4 abas, 70 visuais, 41 medidas DAX, 9 colunas de agrupamento/ordenação, 4 fundos Full HD embutidos, tema laranja e 6 filtros globais sincronizados). Basta abrir no Power BI Desktop para conectar ao MySQL `localhost:3306 / cpd_trabalho`. |
| `assets/tema_cpd_laranja.json` | Tema JSON laranja executivo (`Exibição → Temas → Procurar temas`). |
| `assets/fundos/bg_01_visao_geral.png` | Fundo Full HD 16:9 (`1920×1080`) da **Aba 1: Visão Geral**. |
| `assets/fundos/bg_02_ocorrencias_pareto.png` | Fundo Full HD 16:9 (`1920×1080`) da **Aba 2: Ocorrências & Pareto**. |
| `assets/fundos/bg_03_sla_estabilidade.png` | Fundo Full HD 16:9 (`1920×1080`) da **Aba 3: SLA & Estabilidade**. |
| `assets/fundos/bg_04_performance.png` | Fundo Full HD 16:9 (`1920×1080`) da **Aba 4: Performance & Operação**. |
| `assets/cards/cards_5_header.png` | Faixa transparente dos **5 cards KPI modernos** para uso avulso no topo. |
| `assets/cards/card_01.png` .. `card_05.png` | Os **5 cards KPI individuais** com fundo transparente (`324×156 px`). |

---

## 2. Filtros Globais Sincronizados (Todas as Abas)

A barra lateral escura com acento laranja (`x = 0..256px`) está presente em **todas as 4 abas**, contendo:
- **Navegador de Páginas vertical** (`pageNavigator`) com destaque laranja `#EA580C` na aba ativa.
- **6 Segmentações sincronizadas (`syncGroup`) + Filtros de Nível de Relatório (`filterConfig`)** que filtram simultaneamente todas as 4 páginas:
  1. **Período (Data)** — `dim_data[data_completa]` (Intervalo / Slider)
  2. **Loja / Doca** — `dim_loja[nome_loja]` (Suspenso)
  3. **Setor Responsável** — `dim_setor[nome_setor]` (Suspenso)
  4. **Status Final** — `dim_status[nome_status]` (Suspenso)
  5. **Tipo de Carga** — `fact_recebimento[tipo_carga]` (Suspenso)
  6. **Fornecedor** — `dim_fornecedor[nome_fantasia]` (Suspenso)

---

## 3. Estrutura das 4 Abas, 5 Cards e Gráficos

### Aba 1 — `Visão Geral` (`bg_01_visao_geral.png`)
- **5 Cards Topo:** `[Qtd Entregas]` | `[% Taxa Sucesso]` | `[Total de Divergências]` | `[% Taxa de divergencias]` | `[Lead Time Total (min)]`
- **Gráficos:**
  1. **Evolução Diária (Combo Colunas + Linha):** Eixo X `dim_data[data_curta]` (ordenado por `pk`) | Eixo Y1 `[Qtd Entregas]` e `[Total de Divergências]` | Eixo Y2 `[% Taxa de divergencias]`
  2. **Composição do Lead Time por Loja (Barras Empilhadas):** Eixo Y `dim_loja[nome_loja]` | Eixo X `[Tempo Médio Liberação NFe (min)]` + `[Tempo Médio Espera Pátio (min)]` + `[Tempo Médio Recebimento (min)]`
  3. **Divergências por Setor (Rosca):** Legenda `dim_setor[nome_setor]` | Valores `[Total de Divergências]`
  4. **Entregas por Carga & Entrega (Colunas Agrupadas):** Eixo X `fact_recebimento[tipo_carga]` | Legenda `fact_recebimento[tipo_entrega]` | Eixo Y `[Qtd Entregas]`
  5. **Status Final por Loja (Barras Agrupadas):** Eixo Y `dim_loja[nome_loja]` | Eixo X `[Qtd Entregas Sucesso]`, `[Qtd Entregas Recusadas]`, `[Qtd Pendentes]`

### Aba 2 — `Ocorrências & Pareto` (`bg_02_ocorrencias_pareto.png`)
- **5 Cards Topo:** `[Total de Divergências]` | `[% Indice de Resolucao]` | `[Qtd Entregas Recusadas]` | `[% Taxa de Recusa]` | `[Qtd Pendentes]`
- **Gráficos:**
  1. **Pareto 80/20 — Motivos de Ocorrência (Combo):** Eixo X `dim_ocorrencia[descricao_ocorrencia]` (ordenado decrescente) | Y1 `[Total de Divergências]` | Y2 `[% Pareto Acumulado Ocorrências]`
  2. **Ocorrências por Dia da Semana (Colunas):** Eixo X `dim_data[nome_dia_da_semana]` (ordenado Seg → Dom) | Y `[Qtd Entregas]` e `[Total de Divergências]`
  3. **Ranking de Fornecedores Críticos (Barras):** Eixo Y `dim_fornecedor[nome_fantasia]` | Eixo X `[Total de Divergências]` e `[Qtd Entregas Recusadas]` (+ Tooltips `% Divergência`, `Qtd Entregas`, `Lead Time`)
  4. **Acionamento & Resolução por Comprador (Barras):** Eixo Y `dim_comprador[nome_comprador]` | Eixo X `[Total de Divergências]` vs `[Qtd Divergencias resolvidas]`

### Aba 3 — `SLA & Estabilidade` (`bg_03_sla_estabilidade.png`)
- **5 Cards Topo:** `[Lead Time Total (min)]` | `[Tempo Médio Liberação NFe (min)]` | `[Tempo Médio Espera Pátio (min)]` | `[Tempo Médio Recebimento (min)]` | `[% Dentro do SLA]`
- **3 Blocos de Estabilidade Estatística (suas medidas autorais preservadas):**
  - `[1º o tempo para liberar Nfe]` | `[2º o tempo de espera]` | `[3º o tempo do recebimento]`
- **Gráficos:**
  1. **Evolução dos 3 Tempos Médios por Etapa (Linhas Suaves):** Eixo X `dim_data[data_curta]` | Eixo Y Liberação NF-e, Espera Pátio e Conferência
  2. **Composição do SLA por Tipo de Carga (Barras Empilhadas):** Eixo Y `fact_recebimento[tipo_carga]` | Eixo X as 3 etapas em minutos
  3. **Volume & Lead Time por Faixa de Horário / Turno (Combo):** Eixo X `fact_recebimento[faixa_horario]` | Y1 `[Qtd Entregas]` | Y2 `[Lead Time Total (min)]`

### Aba 4 — `Performance & Operação` (`bg_04_performance.png`)
- **5 Cards Topo:** `[Qtd Recebedores]` | `[Média Entregas por Recebedor]` | `[Qtd Fornecedores ativos]` | `[Qtd Notas]` | `[Score Eficiência CPD]`
- **Gráficos:**
  1. **Performance por Conferente / Recebedor (Combo):** Eixo X `dim_recebedor[nome_recebedor]` | Y1 `[Qtd Entregas]` | Y2 `[Tempo Médio Recebimento (min)]` (+ Tooltips `Produtividade Entregas/Hora`)
  2. **Matriz de Risco de Fornecedores (Dispersão / Bolhas):** Detalhes `dim_fornecedor[nome_fantasia]` | Eixo X `[Qtd Entregas]` | Eixo Y `[% Taxa de divergencias]` | Tamanho `[Lead Time Total (min)]`
  3. **Tabela Analítica de Auditoria:** Data, Loja, Nota, Fornecedor, Carga, Status, Setor, Ocorrência, Comprador, Recebedor, Lead Time (min) e Resolução.

---

## 4. Colunas Calculadas & Ordenação de Eixos (Já incluídas no `.pbit`)

### Em `dim_data`
```dax
dia_semana_num = WEEKDAY('dim_data'[data_completa], 2)
-- Configurar "Classificar por coluna" em dim_data[nome_dia_da_semana] -> dia_semana_num
-- Configurar "Classificar por coluna" em dim_data[nome_mes] -> mes

ano_mes_num = 'dim_data'[ano] * 100 + 'dim_data'[mes]
ano_mes     = FORMAT('dim_data'[data_completa], "MMM/yy") -- Classificar por ano_mes_num
data_curta  = FORMAT('dim_data'[data_completa], "dd/MM")  -- Classificar por pk
```

### Em `fact_recebimento`
```dax
lead_time_linha_min =
COALESCE('fact_recebimento'[minutos_para_liberar_nfe], 0)
+ COALESCE('fact_recebimento'[minutos_espera], 0)
+ COALESCE('fact_recebimento'[minutos_recebimento], 0)

faixa_horario_ord =
IF(
    ISBLANK('fact_recebimento'[hora_chegada]), 9,
    SWITCH(
        TRUE(),
        HOUR('fact_recebimento'[hora_chegada]) < 8, 1,
        HOUR('fact_recebimento'[hora_chegada]) < 12, 2,
        HOUR('fact_recebimento'[hora_chegada]) < 14, 3,
        HOUR('fact_recebimento'[hora_chegada]) < 18, 4,
        5
    )
)

faixa_horario =
IF(
    ISBLANK('fact_recebimento'[hora_chegada]), "Sem Horário",
    SWITCH(
        TRUE(),
        HOUR('fact_recebimento'[hora_chegada]) < 8, "Madrugada (<08h)",
        HOUR('fact_recebimento'[hora_chegada]) < 12, "Manhã (08h-12h)",
        HOUR('fact_recebimento'[hora_chegada]) < 14, "Almoço (12h-14h)",
        HOUR('fact_recebimento'[hora_chegada]) < 18, "Tarde (14h-18h)",
        "Noite (18h+)"
    )
) -- Classificar por faixa_horario_ord

faixa_sla_ord =
VAR _lt = 'fact_recebimento'[lead_time_linha_min]
RETURN SWITCH(TRUE(), _lt <= 30, 1, _lt <= 60, 2, _lt <= 90, 3, 4)

faixa_sla =
VAR _lt = 'fact_recebimento'[lead_time_linha_min]
RETURN SWITCH(TRUE(), _lt <= 30, "Até 30 min", _lt <= 60, "31 a 60 min", _lt <= 90, "61 a 90 min", "Acima de 90 min")
-- Classificar por faixa_sla_ord
```

---

## 5. Todas as 26 Novas Medidas DAX (Já incluídas em `Medidas para analise`)

### Pasta `01. Volume & Status`
```dax
Qtd Entregas Sucesso =
CALCULATE(COUNTROWS('fact_recebimento'), 'fact_recebimento'[sucesso_flag] = 1)

Qtd Entregas Recusadas =
CALCULATE(COUNTROWS('fact_recebimento'), 'fact_recebimento'[sucesso_flag] <> 1)

% Taxa de Recusa =
DIVIDE([Qtd Entregas Recusadas], [Qtd Entregas], 0)

Qtd Pendentes =
CALCULATE(COUNTROWS('fact_recebimento'), 'fact_recebimento'[pendente] = 1)

% Taxa de Pendência =
DIVIDE([Qtd Pendentes], [Qtd Entregas], 0)

Qtd Entregas Sem Divergência =
CALCULATE(COUNTROWS('fact_recebimento'), ISBLANK('fact_recebimento'[ocorrencia_fk]))

% Entregas Conformes (OTIF Doca) =
DIVIDE(
    CALCULATE(
        COUNTROWS('fact_recebimento'),
        'fact_recebimento'[sucesso_flag] = 1,
        ISBLANK('fact_recebimento'[ocorrencia_fk])
    ),
    [Qtd Entregas],
    0
)
```

### Pasta `02. Ocorrências & Pareto`
```dax
Divergências Em Aberto =
MAX(0, [Total de Divergências] - [Qtd Divergencias resolvidas])

% Pareto Acumulado Ocorrências =
VAR _Atual = [Total de Divergências]
VAR _Total = CALCULATE([Total de Divergências], ALLSELECTED('dim_ocorrencia'))
VAR _Acumulado =
    SUMX(
        FILTER(
            ALLSELECTED('dim_ocorrencia'[descricao_ocorrencia]),
            [Total de Divergências] >= _Atual && NOT(ISBLANK([Total de Divergências]))
        ),
        [Total de Divergências]
    )
RETURN
    IF(NOT(ISBLANK(_Atual)) && _Atual > 0, DIVIDE(_Acumulado, _Total, 0))

Ranking Fornecedor Divergências =
IF(
    [Total de Divergências] > 0,
    RANKX(ALLSELECTED('dim_fornecedor'[nome_fantasia]), [Total de Divergências], , DESC, DENSE)
)
```

### Pasta `03. SLA & Tempos`
```dax
Tempo Médio Liberação NFe (min) =
AVERAGE('fact_recebimento'[minutos_para_liberar_nfe])

Tempo Médio Espera Pátio (min) =
AVERAGE('fact_recebimento'[minutos_espera])

Tempo Médio Recebimento (min) =
AVERAGE('fact_recebimento'[minutos_recebimento])

Lead Time Total (min) =
AVERAGEX(
    'fact_recebimento',
    COALESCE('fact_recebimento'[minutos_para_liberar_nfe], 0)
    + COALESCE('fact_recebimento'[minutos_espera], 0)
    + COALESCE('fact_recebimento'[minutos_recebimento], 0)
)

Lead Time Mediano (min) =
MEDIANX(
    'fact_recebimento',
    COALESCE('fact_recebimento'[minutos_para_liberar_nfe], 0)
    + COALESCE('fact_recebimento'[minutos_espera], 0)
    + COALESCE('fact_recebimento'[minutos_recebimento], 0)
)

Lead Time P90 (min) =
PERCENTILEX.INC(
    'fact_recebimento',
    COALESCE('fact_recebimento'[minutos_para_liberar_nfe], 0)
    + COALESCE('fact_recebimento'[minutos_espera], 0)
    + COALESCE('fact_recebimento'[minutos_recebimento], 0),
    0.90
)

Qtd Dentro do SLA =
CALCULATE(
    COUNTROWS('fact_recebimento'),
    'fact_recebimento'[lead_time_linha_min] <= 60,
    'fact_recebimento'[pendente] = 0
)

% Dentro do SLA =
DIVIDE(
    [Qtd Dentro do SLA],
    CALCULATE(COUNTROWS('fact_recebimento'), 'fact_recebimento'[pendente] = 0),
    0
)
```

### Pasta `04. Estabilidade (CV%)`
```dax
CV% Liberação NFe =
DIVIDE(STDEV.S('fact_recebimento'[minutos_para_liberar_nfe]), AVERAGE('fact_recebimento'[minutos_para_liberar_nfe]), 0)

CV% Espera Pátio =
DIVIDE(STDEV.S('fact_recebimento'[minutos_espera]), AVERAGE('fact_recebimento'[minutos_espera]), 0)

CV% Recebimento =
DIVIDE(STDEV.S('fact_recebimento'[minutos_recebimento]), AVERAGE('fact_recebimento'[minutos_recebimento]), 0)
```

### Pasta `05. Performance & Comparativos`
```dax
Média Entregas por Recebedor =
DIVIDE([Qtd Entregas], [Qtd Recebedores], 0)

Produtividade Recebedor (Entregas/Hora) =
DIVIDE([Qtd Entregas], DIVIDE(SUM('fact_recebimento'[minutos_recebimento]), 60, 0), 0)

Score Eficiência CPD =
ROUND(
    ([% Taxa Sucesso] * 0.40
    + (1 - [% Taxa de divergencias]) * 0.30
    + [% Dentro do SLA] * 0.30) * 100,
    1
)

Entregas Mês Anterior =
CALCULATE([Qtd Entregas], DATEADD('dim_data'[data_completa], -1, MONTH))

% Variação Entregas MoM =
VAR _Ant = [Entregas Mês Anterior]
RETURN IF(NOT(ISBLANK(_Ant)) && _Ant > 0, DIVIDE([Qtd Entregas] - _Ant, _Ant))
```
