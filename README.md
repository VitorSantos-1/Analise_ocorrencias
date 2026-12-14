# CPD Analytics — Operações de Recebimento, Ocorrências de Doca & Estabilidade Estatística de SLA

Painel operacional desenvolvido em **Power BI** com **foco 100% na operação logística e de CPD (Centro de Processamento de Dados / Recebimento de Doca)** de uma rede varejista. O relatório monitora em profundidade o fluxo físico e fiscal de entrada de cargas, decompondo gargalos de pátio/doca, variabilidade estatística do processo (`CV%`), resolutividade de anomalias e produtividade individual dos conferentes.

---

## Visão Geral & Posicionamento Operacional

Enquanto a análise comercial olha para contrato e negociação, o **CPD Analytics foi desenhado para quem toca a operação diária de pátio, portaria, lançamento fiscal e conferência física na doca**.

Médias simples escondem o caos operacional: um lead time médio pode parecer aceitável enquanto caminhões formam fila pela manhã e conferentes ficam sobrecarregados. Por isso, este painel combina **gestão de ocorrências em tempo operacional** com **controle estatístico de estabilidade por etapa**, separando exatamente onde o tempo é consumido:
1. **1ª Etapa — Liberação NF-e (CPD Fiscal):** chegada na portaria até validação/lançamento da nota.
2. **2ª Etapa — Espera no Pátio:** fila pós-liberação fiscal até o encoste na doca.
3. **3ª Etapa — Conferência de Doca:** descarga física, contagem cega e encerramento.

> **Nota de confidencialidade:** todos os números, notas fiscais, fornecedores, conferentes, compradores e unidades exibidos nas imagens e no PDF são **100% fictícios e anonimizados**, criados exclusivamente para demonstração de portfólio.

---

## O Problema Operacional que Resolve

- **Gargalos invisíveis entre CPD Fiscal, Pátio e Doca:** identifica com precisão qual dos 3 estágios está puxando o estouro de SLA e em qual tipo de carga (*Mix* vs. *Volume*).
- **Processos instáveis mascarados pela média:** mede o **desvio padrão (± oscilação comum)**, a faixa típica de operação e o **Coeficiente de Variação (`CV%`)**, sinalizando automaticamente processos instáveis e de alto risco operacional.
- **Fila de caminhões e mau dimensionamento de turnos:** cruza volume de entregas e lead time por turno (*1º Manhã*, *2º Almoço*, *3º Tarde*) e dia da semana para balancear escala de equipe e docas.
- **Falta de rastreabilidade nota a nota:** entrega produtividade por conferente de doca, matriz de risco operacional e tabela de **Auditoria NF-e** completa para conferência e tratativa rápida de recusas e pendências (`Sem XML`, `Seguiu Rota`, `Sem Associação`).

---

## Arquitetura Analítica & Principais Medidas (DAX)

Modelagem dimensional (*Star Schema*) conectando **Fato Operação de Doca (grão NF-e)**, **Dimensão Conferente/Recebedor**, **Dimensão Fornecedor**, **Dimensão Ocorrência** e **Calendário/Turnos**:

```DAX
Lead Time Total (min)     = AVERAGE( FatoDoca[MinutosChegadaAteFinal] )
Desvio Padrao Etapa (min) = STDEV.P( FatoDoca[MinutosEtapa] )
Coeficiente Variacao CV%  = DIVIDE( [Desvio Padrao Etapa (min)], AVERAGE( FatoDoca[MinutosEtapa] ) )
Indice de Resolucao %     = DIVIDE( [Divergencias Resolvidas], [Total Divergencias] )
Taxa de Recusa Doca %     = DIVIDE( [Entregas Recusadas], [Total Entregas] )
Aderencia Meta SLA %      = DIVIDE( CALCULATE( [Total Entregas], FatoDoca[LeadTimeMin] <= 60 ), [Total Entregas] )
Score Eficiencia CPD      = ( [Taxa Sucesso %] * 0.50 + [Indice de Resolucao %] * 0.30 + [Aderencia Meta SLA %] * 0.20 ) * 100
```

---

## Estrutura de Páginas do Painel

1. **01 · Visão Geral Operacional** — entregas recebidas, taxa de sucesso, divergências abertas na doca, decomposição visual do gargalo de SLA (*Liberação + Pátio + Descarga*), perfil de carga (*Mix vs. Volume*) e status final (*Sucesso, Recusadas e Backlog Pendente*).
2. **02 · Diagnóstico de Ocorrências & Pareto 80/20** — índice de resolução operacional, taxa de recusa/devolução na doca, curva de Pareto das anomalias, sazonalidade crítica por dia da semana, fornecedores reincidentes e tempo de acionamento/resolução junto ao comercial.
3. **03 · SLA Operacional, Gargalos & Estabilidade Estatística** — cartões de diagnóstico estatístico para cada uma das 3 etapas (*Tempo Médio, Oscilação Comum ±, Faixa Típica e Nível de Instabilidade CV%*), evolução diária comparativa, SLA por tipo de carga e picos por turno.
4. **04 · Performance de Equipe, Matriz de Risco & Auditoria NF-e** — produtividade por conferente de doca (*volume descarregado × tempo médio*), Score Composto de Eficiência do CPD (0–100), dispersão de risco e base auditável nota a nota.

---

## Apresentação Executiva em PDF

> 📄 **[Clique aqui para abrir o PDF da Apresentação Executiva (Carrossel LinkedIn)](docs/Dashboard_CPD_Ocorrencias_LinkedIn.pdf)**

---

## Prints do Relatório por Página

### 01. Capa Executiva
![Capa Executiva](docs/01_Capa_Executiva.png)

### 02. Visão Geral — Operações, Perfil de Carga & Gargalo de SLA
![Visão Geral Operacional](docs/02_Visao_Geral_Operacional.png)

### 03. Diagnóstico de Ocorrências, Pareto 80/20 & Resolutividade
![Diagnóstico de Ocorrências e Pareto](docs/03_Ocorrencias_Pareto_Resolucao.png)

### 04. SLA Operacional em 3 Estágios & Estabilidade Estatística (CV%)
![SLA e Estabilidade Estatística](docs/04_SLA_Estabilidade_Estatistica.png)

### 05. Produtividade de Conferentes (Equipe Doca), Matriz de Risco & Auditoria NF-e
![Performance de Equipe e Auditoria](docs/05_Performance_Equipe_Auditoria.png)

---

## Autor

**José Vitor Santos Pinheiro** — Analytics Engineering & Business Intelligence (Operações & Varejo).
