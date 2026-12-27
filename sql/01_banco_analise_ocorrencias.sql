-- ============================================================================
-- DOCUMENTAÇÃO TÉCNICA E DDL COMPLETO — BANCO DA ANÁLISE DE OCORRÊNCIAS (CPD)
-- ============================================================================
-- Projeto      : Análise de Ocorrências & Recebimento de Mercadorias (CPD)
-- Pasta        : Projetos/Analise_ocorrencias
-- Banco Local  : Projetos/Analise_ocorrencias/cpd.db (SQLite)
-- Banco MySQL  : `cpd_trabalho` (12 tabelas em produção local)
-- Dashboard    : Analise de ocorrência.pbix
-- Aplicações   : Cpd_form_project | nfe-recebimento-cpd (cpd_mysql.py / database.py)
-- Dialeto      : MySQL 8.0+ (com notas técnicas de equivalência SQLite `cpd.db`)
-- ============================================================================
--
-- ARQUITETURA DIMENSIONAL DO MODELO (STAR SCHEMA + RBAC):
--
--       +---------------+      +------------------+      +----------------+
--       |   dim_data    |      |  dim_fornecedor  |      |    dim_loja    |
--       +-------+-------+      +--------+---------+      +--------+-------+
--               |                       |                         |
--               +-----------+-----------+-----------+-------------+
--                           |                       |
--                   +-------+---------------+       |   +-----------------+
--   +---------------+   fact_recebimento    +-------+---+  usuario_loja   |
--   |               +---+----+----+----+----+           +--------+--------+
--   |                   |    |    |    |                         |
-- +-+------------+  +---+--+ | +--+--+ +--------------+  +-------+---------+
-- |dim_ocorrencia|  |status| | |setor| |dim_recebedor |  | dim_usuario_cpd |
-- +------+-------+  +------+ | +--+--+ +--------------+  +-----------------+
--        |                   |    |
--        |          +--------+----+--+
--        +----------+ dim_resolucao  |   (+ dim_comprador vinculado à fato)
--                   +----------------+
--
-- FLUXO DE TEMPOS (SLA OPERACIONAL DA DOCA AO SISTEMA):
--   [hora_chegada] --(minutos_para_liberar_nfe)--> [hora_liberado]
--   [hora_liberado] --------(minutos_espera)-----> [hora_inicio_rec]
--   [hora_inicio_rec] ----(minutos_recebimento)--> [hora_final_rec]
-- ============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

CREATE DATABASE IF NOT EXISTS `cpd_trabalho`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `cpd_trabalho`;

-- ============================================================================
-- 1. TABELAS DIMENSÃO E CONTROLE DE ACESSO (DDL 100% FIEL AO MYSQL/SQLITE)
-- ============================================================================

-- 1.1 Dimensão Calendário (Chave Inteligente AAAAMMDD)
CREATE TABLE IF NOT EXISTS `dim_data` (
  `pk` int NOT NULL COMMENT 'Chave primária no formato AAAAMMDD (ex: 20260715)',
  `data_completa` date NOT NULL COMMENT 'Data civil no formato AAAA-MM-DD',
  `ano` smallint NOT NULL COMMENT 'Ano com 4 dígitos',
  `mes` tinyint NOT NULL COMMENT 'Mês numérico (1 a 12)',
  `dia` tinyint NOT NULL COMMENT 'Dia do mês (1 a 31)',
  `nome_mes` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do mês em português',
  `nome_dia_da_semana` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do dia da semana em português',
  `iso_ano` smallint NOT NULL COMMENT 'Ano da semana ISO-8601',
  `iso_semana` tinyint NOT NULL COMMENT 'Número da semana ISO-8601 (1 a 53)',
  PRIMARY KEY (`pk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão de datas para análise diária, semanal e mensal de recebimentos no CPD';

-- 1.2 Dimensão Lojas / Docas de Recebimento
CREATE TABLE IF NOT EXISTS `dim_loja` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da unidade recebedora',
  `nome_loja` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome único da loja (MATRIZ, MERCADAO, FRANCISCANOS, MERCADINHO)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_loja` (`nome_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Unidades físicas onde ocorrem o check-in de NF-e e a descarga física';

-- 1.3 Dimensão Fornecedores (Emitentes das Notas Fiscais)
CREATE TABLE IF NOT EXISTS `dim_fornecedor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do fornecedor',
  `razao_social` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Razão social oficial do emitente da NF-e',
  `nome_fantasia` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Nome fantasia comercial do fornecedor',
  `cnpj_cpf` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Documento fiscal único (CNPJ/CPF)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `razao_social` (`razao_social`),
  UNIQUE KEY `cnpj_cpf` (`cnpj_cpf`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Cadastro mestre de fornecedores auditados no recebimento';

-- 1.4 Dimensão Compradores
CREATE TABLE IF NOT EXISTS `dim_comprador` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do comprador',
  `nome_comprador` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do comprador titular acionado para tratativa de divergências',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_comprador` (`nome_comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Compradores responsáveis pelos pedidos de compra conferidos pelo CPD';

-- 1.5 Dimensão Recebedores (Conferentes Físicos de Doca)
CREATE TABLE IF NOT EXISTS `dim_recebedor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do conferente de mercadorias',
  `nome_recebedor` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome único do colaborador conferente',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_recebedor` (`nome_recebedor`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Conferentes de doca responsáveis pela contagem cega e inspeção física';

-- 1.6 Dimensão Setores Responsáveis pela Divergência
CREATE TABLE IF NOT EXISTS `dim_setor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do setor',
  `nome_setor` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Setor causador: Comercial, Fornecedor ou CPD',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_setor` (`nome_setor`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Classificação de responsabilidade raiz pelas anomalias no recebimento';

-- 1.7 Dimensão Tipos de Ocorrência
CREATE TABLE IF NOT EXISTS `dim_ocorrencia` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da ocorrência',
  `descricao_ocorrencia` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Motivo padronizado da divergência (ex: Preço maior que pedido, Sem pedido, Avaria, Falta)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `descricao_ocorrencia` (`descricao_ocorrencia`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Catálogo padronizado de anomalias fiscais, comerciais e físicas de recebimento';

-- 1.8 Dimensão Catálogo de Resoluções Vinculadas (Setor + Ocorrência)
CREATE TABLE IF NOT EXISTS `dim_resolucao` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da resolução padronizada',
  `setor_fk` int NOT NULL COMMENT 'FK para dim_setor',
  `ocorrencia_fk` int NOT NULL COMMENT 'FK para dim_ocorrencia',
  `descricao_resolucao` varchar(300) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Desfecho padrão aplicável para o par (Setor, Ocorrência)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `uq_resolucao` (`setor_fk`, `ocorrencia_fk`, `descricao_resolucao`(150)),
  KEY `ocorrencia_fk` (`ocorrencia_fk`),
  CONSTRAINT `dim_resolucao_ibfk_1` FOREIGN KEY (`setor_fk`) REFERENCES `dim_setor` (`pk`) ON DELETE CASCADE,
  CONSTRAINT `dim_resolucao_ibfk_2` FOREIGN KEY (`ocorrencia_fk`) REFERENCES `dim_ocorrencia` (`pk`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Matriz de resoluções guiadas no formulário CPD conforme setor e ocorrência';

-- 1.9 Dimensão Status do Recebimento
CREATE TABLE IF NOT EXISTS `dim_status` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do status',
  `nome_status` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Status final da nota: Recebeu ou Não recebeu',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_status` (`nome_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Desfecho operacional final do veículo/nota fiscal';

-- 1.10 Dimensão Operadores do CPD (Usuários do Sistema)
CREATE TABLE IF NOT EXISTS `dim_usuario_cpd` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do operador CPD',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome completo do operador',
  `email` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'E-mail/login único',
  `senha_hash` varchar(256) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Hash criptográfico da senha',
  `cargo` varchar(80) COLLATE utf8mb4_unicode_ci DEFAULT 'OPERADOR' COMMENT 'Nível RBAC: ADMIN, SUPERVISOR ou OPERADOR',
  `ativo` tinyint(1) NOT NULL DEFAULT '1' COMMENT '1=Usuário ativo, 0=Inativo',
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Timestamp de criação',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `email` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Operadores do CPD autenticados na plataforma de registro de NF-e';

-- 1.11 Vínculo RBAC Usuário x Loja
CREATE TABLE IF NOT EXISTS `usuario_loja` (
  `usuario_fk` int NOT NULL COMMENT 'FK para dim_usuario_cpd',
  `loja_fk` int NOT NULL COMMENT 'FK para dim_loja permitida ao usuário',
  PRIMARY KEY (`usuario_fk`, `loja_fk`),
  KEY `loja_fk` (`loja_fk`),
  CONSTRAINT `usuario_loja_ibfk_1` FOREIGN KEY (`usuario_fk`) REFERENCES `dim_usuario_cpd` (`pk`),
  CONSTRAINT `usuario_loja_ibfk_2` FOREIGN KEY (`loja_fk`) REFERENCES `dim_loja` (`pk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Tabela ponte N:N para isolamento de registros por filial (RBAC)';


-- ============================================================================
-- 2. TABELA FATO DE RECEBIMENTO E OCORRÊNCIAS (`fact_recebimento`)
-- ============================================================================

CREATE TABLE IF NOT EXISTS `fact_recebimento` (
  `fact_id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária artificial do atendimento da NF-e',
  `nota` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Número da Nota Fiscal Eletrônica (NF-e)',
  `obs` text COLLATE utf8mb4_unicode_ci COMMENT 'Relato detalhado da ocorrência ou ressalva de conferência',
  `tipo_entrega` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Classificação logística da entrega',
  `tipo_carga` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Tipo físico da carga (Paletizada, Batida, Refrigerada)',
  `sucesso_flag` tinyint NOT NULL DEFAULT '0' COMMENT '1=Recebimento bem-sucedido, 0=Não recebido/recusado',
  `resolucao` varchar(300) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Texto da resolução adotada para sanar ou recusar a divergência',
  `data_fk` int NOT NULL COMMENT 'FK para dim_data (AAAAMMDD)',
  `loja_fk` int NOT NULL COMMENT 'FK para dim_loja',
  `fornecedor_fk` int NOT NULL COMMENT 'FK para dim_fornecedor',
  `comprador_fk` int DEFAULT NULL COMMENT 'FK para dim_comprador (preenchido quando exige ação comercial)',
  `recebedor_fk` int DEFAULT NULL COMMENT 'FK para dim_recebedor',
  `usuario_fk` int DEFAULT NULL COMMENT 'FK para dim_usuario_cpd autor do lançamento',
  `setor_fk` int DEFAULT NULL COMMENT 'FK para dim_setor causador da divergência',
  `status_fk` int NOT NULL COMMENT 'FK para dim_status',
  `ocorrencia_fk` int DEFAULT NULL COMMENT 'FK para dim_ocorrencia (NULL quando recebimento 100% conforme)',
  `hora_chegada` time DEFAULT NULL COMMENT 'Hora de chegada do caminhão na portaria',
  `hora_liberado` time DEFAULT NULL COMMENT 'Hora em que o CPD liberou a NF-e para descarga',
  `hora_inicio_rec` time DEFAULT NULL COMMENT 'Hora de início da conferência física na doca',
  `hora_final_rec` time DEFAULT NULL COMMENT 'Hora de conclusão da conferência física',
  `minutos_para_liberar_nfe` smallint unsigned DEFAULT NULL COMMENT 'Tempo de análise fiscal/pedido pelo CPD (minutos)',
  `minutos_espera` smallint unsigned DEFAULT NULL COMMENT 'Tempo de fila de pátio pós-liberação até encostar na doca (minutos)',
  `minutos_recebimento` smallint unsigned DEFAULT NULL COMMENT 'Tempo efetivo de descarga e conferência física (minutos)',
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Data/hora de abertura do protocolo',
  `updated_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Data/hora do último fechamento/edição',
  `pendente` tinyint NOT NULL DEFAULT '0' COMMENT '1=Nota em andamento aguardando retorno comercial/doca; 0=Concluída',
  `campos_pendentes` text COLLATE utf8mb4_unicode_ci COMMENT 'Relação de atributos pendentes no salvamento parcial',
  PRIMARY KEY (`fact_id`),
  KEY `comprador_fk` (`comprador_fk`),
  KEY `recebedor_fk` (`recebedor_fk`),
  KEY `usuario_fk` (`usuario_fk`),
  KEY `setor_fk` (`setor_fk`),
  KEY `status_fk` (`status_fk`),
  KEY `ocorrencia_fk` (`ocorrencia_fk`),
  KEY `idx_data` (`data_fk`),
  KEY `idx_loja` (`loja_fk`),
  KEY `idx_fornecedor` (`fornecedor_fk`),
  KEY `idx_nota` (`nota`),
  CONSTRAINT `fact_recebimento_ibfk_1` FOREIGN KEY (`data_fk`) REFERENCES `dim_data` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_2` FOREIGN KEY (`loja_fk`) REFERENCES `dim_loja` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_3` FOREIGN KEY (`fornecedor_fk`) REFERENCES `dim_fornecedor` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_4` FOREIGN KEY (`comprador_fk`) REFERENCES `dim_comprador` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_5` FOREIGN KEY (`recebedor_fk`) REFERENCES `dim_recebedor` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_6` FOREIGN KEY (`usuario_fk`) REFERENCES `dim_usuario_cpd` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_7` FOREIGN KEY (`setor_fk`) REFERENCES `dim_setor` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_8` FOREIGN KEY (`status_fk`) REFERENCES `dim_status` (`pk`),
  CONSTRAINT `fact_recebimento_ibfk_9` FOREIGN KEY (`ocorrencia_fk`) REFERENCES `dim_ocorrencia` (`pk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Tabela fato central da Análise de Ocorrências e SLA de Recebimento';


-- ============================================================================
-- 3. CARGA INICIAL DE DOMÍNIOS FIXOS DO NEGÓCIO (IDEMPOTENTE)
-- ============================================================================

INSERT IGNORE INTO `dim_status` (`nome_status`) VALUES
  ('Recebeu'),
  ('Não recebeu');

INSERT IGNORE INTO `dim_setor` (`nome_setor`) VALUES
  ('Comercial'),
  ('Fornecedor'),
  ('CPD');

INSERT IGNORE INTO `dim_loja` (`nome_loja`) VALUES
  ('MATRIZ'),
  ('MERCADAO'),
  ('FRANCISCANOS'),
  ('MERCADINHO');


-- ============================================================================
-- 4. VIEWS ANALÍTICAS PARA O DASHBOARD `Analise de ocorrência.pbix`
-- ============================================================================

-- 4.1 View Desnormalizada Completa de Recebimentos e SLA
CREATE OR REPLACE VIEW `vw_analise_ocorrencias_completa` AS
SELECT
    fr.fact_id,
    dd.data_completa,
    dd.ano,
    dd.mes,
    dd.nome_mes,
    dd.iso_semana,
    dl.nome_loja                                            AS loja,
    df.razao_social                                         AS fornecedor_razao_social,
    COALESCE(df.nome_fantasia, df.razao_social)             AS fornecedor,
    df.cnpj_cpf,
    fr.nota,
    ds.nome_status                                          AS status_final,
    fr.sucesso_flag,
    fr.pendente,
    COALESCE(do2.descricao_ocorrencia, 'Sem Ocorrência')    AS ocorrencia,
    CASE WHEN fr.ocorrencia_fk IS NOT NULL THEN 1 ELSE 0 END AS tem_ocorrencia_flag,
    COALESCE(dset.nome_setor, 'Sem Divergência')            AS setor_responsavel,
    COALESCE(dc.nome_comprador, 'Não Acionado')             AS comprador,
    COALESCE(dr.nome_recebedor, 'Não Informado')            AS recebedor,
    COALESCE(du.nome, 'Sistema')                            AS operador_cpd,
    fr.tipo_entrega,
    fr.tipo_carga,
    fr.hora_chegada,
    fr.hora_liberado,
    fr.hora_inicio_rec,
    fr.hora_final_rec,
    fr.minutos_para_liberar_nfe,
    fr.minutos_espera,
    fr.minutos_recebimento,
    (
      COALESCE(fr.minutos_para_liberar_nfe, 0) +
      COALESCE(fr.minutos_espera, 0) +
      COALESCE(fr.minutos_recebimento, 0)
    )                                                       AS lead_time_total_doca_min,
    fr.resolucao,
    fr.obs
FROM `fact_recebimento` fr
INNER JOIN `dim_data` dd         ON dd.pk = fr.data_fk
INNER JOIN `dim_loja` dl         ON dl.pk = fr.loja_fk
INNER JOIN `dim_fornecedor` df   ON df.pk = fr.fornecedor_fk
INNER JOIN `dim_status` ds       ON ds.pk = fr.status_fk
LEFT JOIN  `dim_ocorrencia` do2  ON do2.pk = fr.ocorrencia_fk
LEFT JOIN  `dim_setor` dset      ON dset.pk = fr.setor_fk
LEFT JOIN  `dim_comprador` dc    ON dc.pk = fr.comprador_fk
LEFT JOIN  `dim_recebedor` dr    ON dr.pk = fr.recebedor_fk
LEFT JOIN  `dim_usuario_cpd` du  ON du.pk = fr.usuario_fk;

-- ============================================================================
-- 5. CONSULTAS DE KPIS OPERACIONAIS E PARETO DE CAUSAS RAÍZES
-- ============================================================================

-- [KPI 01] Resumo Executivo por Loja: Total de NFs, Taxa de Divergência %, Recusas % e SLA Médio:
/*
SELECT
    ano,
    mes,
    loja,
    COUNT(*)                                                        AS total_nfs_processadas,
    SUM(CASE WHEN status_final = 'Recebeu' THEN 1 ELSE 0 END)       AS nfs_recebidas,
    SUM(CASE WHEN status_final = 'Não recebeu' THEN 1 ELSE 0 END)   AS nfs_recusadas,
    SUM(tem_ocorrencia_flag)                                        AS nfs_com_ocorrencia,
    ROUND(AVG(tem_ocorrencia_flag) * 100, 2)                        AS taxa_divergencia_pct,
    ROUND(AVG(sucesso_flag) * 100, 2)                               AS taxa_sucesso_recebimento_pct,
    ROUND(AVG(minutos_para_liberar_nfe), 1)                         AS sla_medio_liberacao_cpd_min,
    ROUND(AVG(minutos_espera), 1)                                   AS sla_medio_espera_patio_min,
    ROUND(AVG(minutos_recebimento), 1)                              AS sla_medio_descarga_doca_min,
    ROUND(AVG(lead_time_total_doca_min), 1)                         AS lead_time_total_medio_min
FROM vw_analise_ocorrencias_completa
WHERE pendente = 0
GROUP BY ano, mes, loja
ORDER BY ano DESC, mes DESC, total_nfs_processadas DESC;
*/

-- [KPI 02] Pareto (80/20) de Ocorrências por Setor Responsável e Comprador:
/*
WITH contagem_causas AS (
    SELECT
        setor_responsavel,
        ocorrencia,
        COUNT(*) AS qtd_ocorrencias
    FROM vw_analise_ocorrencias_completa
    WHERE tem_ocorrencia_flag = 1
    GROUP BY setor_responsavel, ocorrencia
)
SELECT
    setor_responsavel,
    ocorrencia,
    qtd_ocorrencias,
    ROUND(qtd_ocorrencias / SUM(qtd_ocorrencias) OVER () * 100, 2) AS share_pct,
    ROUND(
        SUM(qtd_ocorrencias) OVER (ORDER BY qtd_ocorrencias DESC ROWS UNBOUNDED PRECEDING)
        / SUM(qtd_ocorrencias) OVER () * 100,
        2
    ) AS pareto_acumulado_pct
FROM contagem_causas
ORDER BY qtd_ocorrencias DESC;
*/

-- [KPI 03] Top 15 Fornecedores Críticos (Maior Índice de Divergência / Devolução na Doca):
/*
SELECT
    fornecedor,
    cnpj_cpf,
    COUNT(*)                                                      AS total_entregas,
    SUM(tem_ocorrencia_flag)                                      AS entregas_com_divergencia,
    SUM(CASE WHEN status_final = 'Não recebeu' THEN 1 ELSE 0 END) AS entregas_devolvidas,
    ROUND(AVG(tem_ocorrencia_flag) * 100, 2)                      AS indice_divergencia_pct
FROM vw_analise_ocorrencias_completa
GROUP BY fornecedor, cnpj_cpf
HAVING COUNT(*) >= 3
ORDER BY entregas_com_divergencia DESC, indice_divergencia_pct DESC
LIMIT 15;
*/

-- NOTA DE COMPATIBILIDADE SQLITE (`Projetos/Analise_ocorrencias/cpd.db`):
-- No arquivo SQLite local `cpd.db`, os mesmos nomes de 12 tabelas e colunas são
-- utilizados nativamente com tipos `INTEGER PRIMARY KEY AUTOINCREMENT` e `TEXT`.

SET FOREIGN_KEY_CHECKS = 1;
