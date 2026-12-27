-- ============================================================================
-- CATÁLOGO MESTRE E DDL DOCUMENTADO DE TODOS OS BANCOS DE DADOS DO ECOSSISTEMA
-- ============================================================================
-- Arquivo      : 02_todos_os_bancos_documentados.sql
-- Escopo       : Documentação técnica, arquitetural e DDL completo de todos os
--                bancos de dados (Operacionais, Transacionais e Analíticos/BI)
-- Dialeto Base : MySQL 8.0+ (InnoDB, utf8mb4) com notas de compatibilidade SQLite
-- Codificação  : UTF-8
-- ============================================================================
--
-- SUMÁRIO EXECUTIVO DA ARQUITETURA DE DADOS DO VAREJO:
-- Este script consolida e documenta integralmente todos os bancos de dados que
-- sustentam os painéis de Business Intelligence (Power BI), pipelines ETL em
-- Python e aplicações operacionais da rede varejista:
--
--   [BANCO 01] analise_setorial  (MySQL - 7 tabelas)
--              -> Data Mart Star Schema de performance comercial por setor,
--                 submercadológico, produto, loja e comprador (Curva ABC e PVM).
--
--   [BANCO 02] cpd_trabalho      (MySQL - 12 tabelas | SQLite espelho: cpd.db)
--              -> Sistema e Data Mart de Recebimento de Mercadorias (NF-e) no
--                 CPD, controle de doca/SLA, divergências, resoluções e RBAC.
--
--   [BANCO 03] trocas            (MySQL - 6 tabelas | Fontes: extrato_dados.xlsx, balanco.xlsx)
--              -> Data Mart de Logística Reversa, Perdas, Avarias e Vencimentos,
--                 com chave hash MD5 idempotente e metas/limites mensais.
--
--   [BANCO 04] orcamento         (MySQL - 5 tabelas | Fonte: orcamento.xlsm)
--              -> Data Mart de Planejamento e Controle Orçamentário de Compras
--                 (Open-to-Buy semanal, CMV, margem alvo e execução de meta).
--
--   [BANCO 05] mix_ofertas       (MySQL - 10 tabelas)
--              -> Banco transacional colaborativo do Sistema de Mix de Ofertas
--                 e Encartes (campanhas, cotas por comprador, pool e auditoria).
--
--   [BANCO 06] sav               (MySQL - 25 tabelas | SQLite dev: sav_dev.db)
--              -> Sistema de Auditoria de Vencimentos (controle físico por lote,
--                 validade, giro diário, probabilidade de venda e alertas).
--
--   [BANCO 07] analise_metas     ( Camada Relacional de Banco_Analise_Metas.xlsx )
--              -> Consolidação mensal de Metas vs. Realizado de Vendas, Compras
--                 e Margem extraída via pipeline Python (gerar_banco_metas.py).
--
--   [BANCO 08] analise_comercial ( SQLite local: banco_analise_comercial.db / Power BI )
--              -> Visão Executiva Comercial e Operacional Consolidada.
--
--   [BANCO 09] price_intelligence ( SQLite: historico_precos.db / MySQL Analytics )
--              -> Inteligência Competitiva de Preços (monitoramento concorrencial).
--
-- ============================================================================
-- MAPA DE DIMENSÕES CONFORMADAS (CONFORMED DIMENSIONS ENTRE OS BANCOS):
-- ----------------------------------------------------------------------------
-- 1. UNIDADES DE LOJA (4 Lojas Físicas + Consolidação Empresa):
--    ID | analise_setorial | Analise_metas | Analise_trocas       | sav (sede)
--    ---+------------------+---------------+----------------------+------------
--     1 | MATRIZ           | LOJA 01       | Centro / Lj01-Centro | MATRIZ
--     2 | MERCADAO         | LOJA 02       | Mercadão / Bacana    | BACANA
--     3 | FRANCISCANOS     | FILIAL 01     | Opção Jua / Lj03     | FRANCISCANOS
--     4 | MERCADINHO       | BELA VISTA    | Mercadinho / Lj04    | MERCADINHO
--
-- 2. COMPRADORES / GESTORES DE CATEGORIA:
--    ALLAN, JHONNE, ANA (histórico anterior: VICTOR), MARIO, EDNA.
--
-- 3. CHAVES DE INTEGRAÇÃO INTER-BANCOS:
--    - Produto      : analise_setorial.dim_produto.pk_produto
--                  <-> trocas.dim_produtos.pk_produto
--                  <-> mix_ofertas.produtos.codigo
--                  <-> sav.produto.cod_interno
--    - Mercadológico: analise_setorial.dim_mercadologico.pk_mercadologico
--                  <-> orcamento.dim_mercadologico.Id_Mercadologico
--                  <-> trocas.dim_mercadologico.pk_mercadologico
-- ============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;


-- ############################################################################
-- BANCO 01: analise_setorial (MySQL 8.0)
-- Finalidade : Data Mart Dimensional (Star Schema / Snowflake em Submercadológico)
--              para análise de Faturamento, Lucro Bruto, Margem %, Volume,
--              Curva ABC de Produtos e Decomposição PVM (Preço, Volume e Mix).
-- Pipelines  : script_cadastro_setorial.py e script_analise_setorial.py
-- Consumo BI : analise setorial.pbix | analise_setorial_modelo_claro.pbix
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `analise_setorial`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `analise_setorial`;

-- 1.1 Dimensão de Compradores (Gestores Comerciais responsáveis pelas seções)
CREATE TABLE IF NOT EXISTS `dim_comprador` (
  `pk_comprador` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária substituta (Surrogate Key) do comprador',
  `descricao_comprador` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do comprador responsável (ex: ALLAN, JHONNE, ANA, MARIO, EDNA)',
  PRIMARY KEY (`pk_comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão de compradores/gestores comerciais das categorias';

-- 1.2 Dimensão de Lojas (Unidades físicas da rede)
CREATE TABLE IF NOT EXISTS `dim_loja` (
  `pk_loja` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da loja (1=MATRIZ, 2=MERCADAO, 3=FRANCISCANOS, 4=MERCADINHO)',
  `descricao_loja` varchar(250) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome oficial da unidade de varejo',
  PRIMARY KEY (`pk_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão de lojas físicas da rede';

-- 1.3 Dimensão Mercadológico (Departamento / Seção de Nível 1)
CREATE TABLE IF NOT EXISTS `dim_mercadologico` (
  `pk_mercadologico` int NOT NULL AUTO_INCREMENT COMMENT 'Código numérico do setor mercadológico (ex: 1 a 22, extraído do prefixo N1)',
  `descricao_mercadologico` varchar(250) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição da seção mercadológica (ex: MERCEARIA SALGADA, BEBIDAS, LIMPEZA)',
  `fk_comprador` int DEFAULT NULL COMMENT 'FK para dim_comprador indicando o gestor titular da seção',
  PRIMARY KEY (`pk_mercadologico`),
  KEY `fk_comprador` (`fk_comprador`),
  CONSTRAINT `dim_mercadologico_ibfk_1` FOREIGN KEY (`fk_comprador`) REFERENCES `dim_comprador` (`pk_comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão de setores mercadológicos (Nível 1) vinculada ao comprador responsável';

-- 1.4 Dimensão Submercadológico (Grupo / Categoria de Nível 2)
-- Nota Arquitetural: Possui chave primária composta (pk_submercadologico, fk_mercadologico)
-- pois o código de subgrupo (ex: 013) repete-se dentro de diferentes seções (ex: 001.013 vs 002.013).
CREATE TABLE IF NOT EXISTS `dim_submercadologico` (
  `pk_submercadologico` int NOT NULL COMMENT 'Código numérico do subgrupo dentro do mercadológico (Nível 2)',
  `descricao_submercadologico` varchar(250) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome descritivo do submercadológico/subcategoria',
  `fk_mercadologico` int NOT NULL COMMENT 'Código do mercadológico pai (Nível 1)',
  `id_unico_submercadologico` varchar(30) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Chave natural composta formatada (ex: 001_013) para relacionamento unívoco no Power BI',
  PRIMARY KEY (`pk_submercadologico`, `fk_mercadologico`),
  KEY `fk_mercadologico` (`fk_mercadologico`),
  CONSTRAINT `dim_submercadologico_ibfk_1` FOREIGN KEY (`fk_mercadologico`) REFERENCES `dim_mercadologico` (`pk_mercadologico`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão de subgrupos mercadológicos (Nível 2) com chave composta';

-- 1.5 Dimensão de Produtos (Catálogo Mestre de SKUs - ~68,5 mil SKUs)
CREATE TABLE IF NOT EXISTS `dim_produto` (
  `pk_produto` int NOT NULL AUTO_INCREMENT COMMENT 'Código PLU / SKU interno do produto no ERP',
  `descricao_produto` varchar(250) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição comercial completa do item',
  `codigo_identificacao` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Hierarquia mercadológica completa de origem no ERP (ex: 001.013.003)',
  `fk_mercadologico` int NOT NULL COMMENT 'FK para o setor mercadológico (Nível 1)',
  `fk_submercadologico` int NOT NULL COMMENT 'Parte da FK composta para o submercadológico (Nível 2)',
  `id_unico_submercadologico` varchar(30) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Chave concatenada ZFILL (ex: 001_013) gerada pelo script_cadastro_setorial.py',
  PRIMARY KEY (`pk_produto`),
  KEY `fk_mercadologico` (`fk_mercadologico`),
  KEY `fk_dim_produto_submerc` (`fk_submercadologico`, `fk_mercadologico`),
  CONSTRAINT `dim_produto_ibfk_1` FOREIGN KEY (`fk_mercadologico`) REFERENCES `dim_mercadologico` (`pk_mercadologico`),
  CONSTRAINT `fk_dim_produto_submerc` FOREIGN KEY (`fk_submercadologico`, `fk_mercadologico`) REFERENCES `dim_submercadologico` (`pk_submercadologico`, `fk_mercadologico`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Catálogo mestre de produtos (SKUs) vinculado à árvore mercadológica';

-- 1.6 Tabela Fato de Análise Setorial (Grão: Produto x Loja x Mês/Competência)
CREATE TABLE IF NOT EXISTS `fato_analise_setorial` (
  `pk_fato_analise_setorial` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador sequencial do registro na tabela fato',
  `fk_produto` int NOT NULL COMMENT 'FK para dim_produto (SKU vendido)',
  `fk_loja` int NOT NULL COMMENT 'FK para dim_loja (Unidade de venda)',
  `quantidade` int NOT NULL COMMENT 'Volume físico comercializado no período',
  `venda` decimal(10,2) NOT NULL COMMENT 'Faturamento bruto/líquido realizado em R$',
  `lucro` decimal(10,2) NOT NULL COMMENT 'Lucro bruto apurado em R$ (Venda - Custo)',
  `data` date NOT NULL COMMENT 'Data de competência do lote (padronizada no 1º dia do mês: AAAA-MM-01)',
  PRIMARY KEY (`pk_fato_analise_setorial`),
  KEY `fk_produto` (`fk_produto`),
  KEY `fk_loja` (`fk_loja`),
  CONSTRAINT `fato_analise_setorial_ibfk_1` FOREIGN KEY (`fk_produto`) REFERENCES `dim_produto` (`pk_produto`),
  CONSTRAINT `fato_analise_setorial_ibfk_2` FOREIGN KEY (`fk_loja`) REFERENCES `dim_loja` (`pk_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Fato mensal de vendas, volume e lucro por SKU e loja';

-- 1.7 Tabela Auxiliar Legada (Mantida para fidelidade estrutural com o servidor MySQL)
CREATE TABLE IF NOT EXISTS `orcamento` (
  `id` int NOT NULL COMMENT 'Identificador de registro auxiliar',
  `name` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição do registro auxiliar',
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Timestamp de criação',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Tabela auxiliar legada presente no schema físico analise_setorial (sem registros ativos)';


-- ############################################################################
-- BANCO 02: cpd_trabalho (MySQL 8.0 | Espelho Local SQLite: cpd.db)
-- Finalidade : Gestão Operacional e Analítica de Recebimento de NF-e no CPD,
--              monitoramento de SLA de pátio/doca, auditoria de divergências
--              entre pedido de compra e nota fiscal, e responsabilidade por setor.
-- Aplicações : Cpd_form_project | nfe-recebimento-cpd (FastAPI + Desktop)
-- Consumo BI : Analise de ocorrência.pbix | Analise comercial.pbix
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `cpd_trabalho`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `cpd_trabalho`;

-- 2.1 Dimensão de Compradores Acionados em Divergências
CREATE TABLE IF NOT EXISTS `dim_comprador` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do comprador no módulo CPD',
  `nome_comprador` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome único do comprador responsável pelo pedido',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_comprador` (`nome_comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Compradores responsáveis pela tratativa comercial de divergências de NF-e';

-- 2.2 Dimensão de Datas (Calendário Operacional CPD)
CREATE TABLE IF NOT EXISTS `dim_data` (
  `pk` int NOT NULL COMMENT 'Chave inteira inteligente no formato AAAAMMDD (ex: 20260715)',
  `data_completa` date NOT NULL COMMENT 'Data completa ISO (AAAA-MM-DD)',
  `ano` smallint NOT NULL COMMENT 'Ano civil (4 dígitos)',
  `mes` tinyint NOT NULL COMMENT 'Número do mês (1 a 12)',
  `dia` tinyint NOT NULL COMMENT 'Dia do mês (1 a 31)',
  `nome_mes` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do mês em português',
  `nome_dia_da_semana` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Dia da semana por extenso',
  `iso_ano` smallint NOT NULL COMMENT 'Ano padrão ISO-8601',
  `iso_semana` tinyint NOT NULL COMMENT 'Semana do ano padrão ISO-8601 (1 a 53)',
  PRIMARY KEY (`pk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Dimensão calendário diária para análise temporal de recebimentos e SLA';

-- 2.3 Dimensão de Fornecedores (Emitentes das NF-es - ~2.145 cadastrados)
CREATE TABLE IF NOT EXISTS `dim_fornecedor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do fornecedor',
  `razao_social` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Razão social oficial do fornecedor na NF-e',
  `nome_fantasia` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Nome fantasia do fornecedor/indústria',
  `cnpj_cpf` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'CNPJ ou CPF formatado ou numérico único',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `razao_social` (`razao_social`),
  UNIQUE KEY `cnpj_cpf` (`cnpj_cpf`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Cadastro mestre de fornecedores entregadores de mercadoria';

-- 2.4 Dimensão de Lojas (Docas de Recebimento)
CREATE TABLE IF NOT EXISTS `dim_loja` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da loja no CPD',
  `nome_loja` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome da loja recebedora (MATRIZ, MERCADAO, FRANCISCANOS, MERCADINHO)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_loja` (`nome_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Unidades/docas habilitadas para recebimento de notas fiscais';

-- 2.5 Dimensão de Ocorrências (Tipificação da Divergência)
CREATE TABLE IF NOT EXISTS `dim_ocorrencia` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do tipo de ocorrência',
  `descricao_ocorrencia` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição padronizada (ex: Preço divergente, Sem pedido, Quantidade a maior, Validade curta)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `descricao_ocorrencia` (`descricao_ocorrencia`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Catálogo padronizado de tipos de divergências e ocorrências no recebimento';

-- 2.6 Dimensão de Recebedores (Conferentes Físicos de Doca)
CREATE TABLE IF NOT EXISTS `dim_recebedor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do conferente/recebedor',
  `nome_recebedor` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do conferente responsável pela descarga e conferência cega',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_recebedor` (`nome_recebedor`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Conferentes físicos de doca das lojas';

-- 2.7 Dimensão de Setores Responsáveis pela Divergência
CREATE TABLE IF NOT EXISTS `dim_setor` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do setor causador/responsável',
  `nome_setor` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Setor responsável: Comercial, Fornecedor ou CPD',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_setor` (`nome_setor`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Setores passíveis de responsabilização por ocorrências no recebimento';

-- 2.8 Dimensão de Resoluções Padronizadas (Matriz Setor x Ocorrência -> Ação)
CREATE TABLE IF NOT EXISTS `dim_resolucao` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da resolução padrão',
  `setor_fk` int NOT NULL COMMENT 'FK para dim_setor',
  `ocorrencia_fk` int NOT NULL COMMENT 'FK para dim_ocorrencia',
  `descricao_resolucao` varchar(300) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Ação corretiva adotada (ex: Carta de correção, Devolução parcial, Ajuste de pedido)',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `uq_resolucao` (`setor_fk`, `ocorrencia_fk`, `descricao_resolucao`(150)),
  KEY `ocorrencia_fk` (`ocorrencia_fk`),
  CONSTRAINT `dim_resolucao_ibfk_1` FOREIGN KEY (`setor_fk`) REFERENCES `dim_setor` (`pk`) ON DELETE CASCADE,
  CONSTRAINT `dim_resolucao_ibfk_2` FOREIGN KEY (`ocorrencia_fk`) REFERENCES `dim_ocorrencia` (`pk`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Catálogo encadeado de resoluções válidas por setor e tipo de ocorrência';

-- 2.9 Dimensão de Status Final do Recebimento
CREATE TABLE IF NOT EXISTS `dim_status` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do status',
  `nome_status` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Desfecho da nota: Recebeu ou Não recebeu',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `nome_status` (`nome_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Status final do atendimento da NF-e na portaria/doca';

-- 2.10 Dimensão de Usuários Operadores do Sistema CPD (Autenticação e RBAC)
CREATE TABLE IF NOT EXISTS `dim_usuario_cpd` (
  `pk` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do operador de CPD',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome completo do usuário',
  `email` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'E-mail/login único de acesso',
  `senha_hash` varchar(256) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Hash criptográfico da senha (SHA-256/bcrypt)',
  `cargo` varchar(80) COLLATE utf8mb4_unicode_ci DEFAULT 'OPERADOR' COMMENT 'Perfil RBAC: ADMIN, SUPERVISOR ou OPERADOR',
  `ativo` tinyint(1) NOT NULL DEFAULT '1' COMMENT 'Flag de usuário ativo (1=Sim, 0=Inativo)',
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Data/hora de cadastro do operador',
  PRIMARY KEY (`pk`),
  UNIQUE KEY `email` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Usuários autenticados no formulário operacional do CPD';

-- 2.11 Tabela Associativa RBAC Usuário x Loja (Escopo de Visibilidade)
CREATE TABLE IF NOT EXISTS `usuario_loja` (
  `usuario_fk` int NOT NULL COMMENT 'FK para dim_usuario_cpd',
  `loja_fk` int NOT NULL COMMENT 'FK para dim_loja autorizada para o operador',
  PRIMARY KEY (`usuario_fk`, `loja_fk`),
  KEY `loja_fk` (`loja_fk`),
  CONSTRAINT `usuario_loja_ibfk_1` FOREIGN KEY (`usuario_fk`) REFERENCES `dim_usuario_cpd` (`pk`),
  CONSTRAINT `usuario_loja_ibfk_2` FOREIGN KEY (`loja_fk`) REFERENCES `dim_loja` (`pk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Controle de acesso multi-loja (RBAC) por operador do CPD';

-- 2.12 Tabela Fato de Recebimento e Ocorrências (Grão: 1 Atendimento de NF-e)
CREATE TABLE IF NOT EXISTS `fact_recebimento` (
  `fact_id` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do registro de recebimento',
  `nota` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Número da Nota Fiscal Eletrônica (NF-e)',
  `obs` text COLLATE utf8mb4_unicode_ci COMMENT 'Observações detalhadas registradas pelo operador/conferente',
  `tipo_entrega` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Modalidade da entrega (ex: Direta, Cross-docking, Bonificação)',
  `tipo_carga` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Natureza/acondicionamento da carga (ex: Paletizada, Batida, Frigorificada)',
  `sucesso_flag` tinyint NOT NULL DEFAULT '0' COMMENT 'Indicador binário de recebimento limpo/sucesso (1=Sucesso, 0=Recusa/Falha)',
  `resolucao` varchar(300) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição da solução aplicada à divergência',
  `data_fk` int NOT NULL COMMENT 'FK para dim_data (AAAAMMDD)',
  `loja_fk` int NOT NULL COMMENT 'FK para dim_loja',
  `fornecedor_fk` int NOT NULL COMMENT 'FK para dim_fornecedor',
  `comprador_fk` int DEFAULT NULL COMMENT 'FK para dim_comprador acionado (quando aplicável)',
  `recebedor_fk` int DEFAULT NULL COMMENT 'FK para dim_recebedor (conferente físico)',
  `usuario_fk` int DEFAULT NULL COMMENT 'FK para dim_usuario_cpd que lançou o registro',
  `setor_fk` int DEFAULT NULL COMMENT 'FK para dim_setor responsável pela divergência (NULL se sem divergência)',
  `status_fk` int NOT NULL COMMENT 'FK para dim_status (Recebeu / Não recebeu)',
  `ocorrencia_fk` int DEFAULT NULL COMMENT 'FK para dim_ocorrencia (NULL quando recebimento sem ressalvas)',
  `hora_chegada` time DEFAULT NULL COMMENT 'Horário de chegada do veículo na portaria/doca',
  `hora_liberado` time DEFAULT NULL COMMENT 'Horário de liberação fiscal da NF-e pelo CPD',
  `hora_inicio_rec` time DEFAULT NULL COMMENT 'Horário de início da conferência física/descarregamento',
  `hora_final_rec` time DEFAULT NULL COMMENT 'Horário de término do recebimento físico',
  `minutos_para_liberar_nfe` smallint unsigned DEFAULT NULL COMMENT 'SLA CPD: Minutos entre hora_chegada e hora_liberado',
  `minutos_espera` smallint unsigned DEFAULT NULL COMMENT 'SLA Pátio: Minutos entre hora_liberado e hora_inicio_rec',
  `minutos_recebimento` smallint unsigned DEFAULT NULL COMMENT 'SLA Doca: Minutos entre hora_inicio_rec e hora_final_rec',
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Timestamp de criação do lançamento',
  `updated_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Timestamp da última atualização',
  `pendente` tinyint NOT NULL DEFAULT '0' COMMENT 'Flag de rascunho/pendência de fechamento (1=Pendente, 0=Finalizado)',
  `campos_pendentes` text COLLATE utf8mb4_unicode_ci COMMENT 'Lista de campos aguardando preenchimento posterior',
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
  COMMENT='Fato transacional de recebimento de NF-es, tempos de SLA e ocorrências';


-- ############################################################################
-- BANCO 03: trocas (MySQL 8.0)
-- Finalidade : Controle de Trocas, Devoluções, Avarias e Perdas de Estoque,
--              conciliando Extrato Diário + Balanço Físico Mensal contra o
--              Limite Aceitável de Trocas sobre Faturamento/Tendência.
-- Pipelines  : fluxo_trocas.py, normalizar_banco.py, fix_duplicatas.py
-- Consumo BI : Analise de trocas.pbix
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `trocas`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_general_ci;

USE `trocas`;

-- 3.1 Dimensão Comprador
CREATE TABLE IF NOT EXISTS `dim_comprador` (
  `pk_comprador` int NOT NULL COMMENT 'Identificador único do comprador',
  `comprador` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome do comprador responsável pela negociação de trocas/acordos',
  PRIMARY KEY (`pk_comprador`),
  UNIQUE KEY `uq_comprador_nome` (`comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Dimensão de compradores para gestão de trocas junto aos fornecedores';

-- 3.2 Dimensão Lojas
CREATE TABLE IF NOT EXISTS `dim_lojas` (
  `pk_loja` int NOT NULL COMMENT 'Identificador único da loja (1 a 4)',
  `loja` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome da unidade onde ocorreu a avaria/troca',
  PRIMARY KEY (`pk_loja`),
  UNIQUE KEY `uq_lojas_nome` (`loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Dimensão de lojas do módulo de trocas e perdas';

-- 3.3 Dimensão Mercadológico
CREATE TABLE IF NOT EXISTS `dim_mercadologico` (
  `pk_mercadologico` int NOT NULL COMMENT 'Identificador do setor mercadológico',
  `mercadologico` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome do setor mercadológico',
  `fk_comprador` int DEFAULT NULL COMMENT 'FK para dim_comprador titular',
  PRIMARY KEY (`pk_mercadologico`),
  UNIQUE KEY `uq_mercadologico_nome` (`mercadologico`),
  KEY `fk_comprador` (`fk_comprador`),
  CONSTRAINT `dim_mercadologico_ibfk_1` FOREIGN KEY (`fk_comprador`) REFERENCES `dim_comprador` (`pk_comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Setores mercadológicos associados aos compradores para limites de trocas';

-- 3.4 Dimensão Produtos
CREATE TABLE IF NOT EXISTS `dim_produtos` (
  `pk_produto` int NOT NULL COMMENT 'Código PLU / ID do produto no ERP',
  `produto` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Descrição resumida do produto',
  `fk_mercadologico` int DEFAULT NULL COMMENT 'FK para dim_mercadologico',
  PRIMARY KEY (`pk_produto`),
  KEY `fk_mercadologico` (`fk_mercadologico`),
  CONSTRAINT `dim_produtos_ibfk_1` FOREIGN KEY (`fk_mercadologico`) REFERENCES `dim_mercadologico` (`pk_mercadologico`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Catálogo de produtos movimentados no estoque de trocas';

-- 3.5 Fato Mensal de Metas, Tendência de Vendas e Limite de Trocas
CREATE TABLE IF NOT EXISTS `fato_mensal` (
  `pk_meta` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária sequencial da meta mensal',
  `_data` date NOT NULL COMMENT 'Data de referência do mês (1º dia do mês: AAAA-MM-01)',
  `id_loja` int NOT NULL COMMENT 'FK para dim_lojas',
  `fk_comprador` int NOT NULL COMMENT 'FK para dim_comprador',
  `fk_mercadologico` int NOT NULL COMMENT 'FK para dim_mercadologico',
  `meta_faturamento` decimal(12,2) DEFAULT NULL COMMENT 'Meta de faturamento mensal do setor na loja (R$)',
  `tendencia_vendas` decimal(12,2) DEFAULT NULL COMMENT 'Projeção/tendência linear de fechamento de vendas no mês (R$)',
  `limite_trocas` decimal(12,2) DEFAULT NULL COMMENT 'Teto financeiro aceitável para trocas/avarias no mês (R$)',
  PRIMARY KEY (`pk_meta`),
  KEY `id_loja` (`id_loja`),
  KEY `fk_comprador` (`fk_comprador`),
  KEY `fk_mercadologico` (`fk_mercadologico`),
  CONSTRAINT `fato_mensal_ibfk_1` FOREIGN KEY (`id_loja`) REFERENCES `dim_lojas` (`pk_loja`),
  CONSTRAINT `fato_mensal_ibfk_2` FOREIGN KEY (`fk_comprador`) REFERENCES `dim_comprador` (`pk_comprador`),
  CONSTRAINT `fato_mensal_ibfk_3` FOREIGN KEY (`fk_mercadologico`) REFERENCES `dim_mercadologico` (`pk_mercadologico`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Metas mensais de faturamento, tendência de vendas e orçamento limite de trocas';

-- 3.6 Fato Movimentação Física e Financeira de Trocas (Idempotente via MD5)
CREATE TABLE IF NOT EXISTS `fato_movimentacao` (
  `pk_transacao_hash` varchar(255) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Hash MD5 determinístico (data+produto+loja+qtds+motivo) evitando duplicidade em reprocessamentos ETL',
  `_data` datetime NOT NULL COMMENT 'Data e hora exata da movimentação de estoque de troca/balanço',
  `fk_produto` int NOT NULL COMMENT 'FK para dim_produtos',
  `fk_loja` int NOT NULL COMMENT 'FK para dim_lojas',
  `estoque_anterior` decimal(12,2) NOT NULL COMMENT 'Saldo do estoque de troca antes da movimentação',
  `quantidade_entrada` decimal(12,2) NOT NULL COMMENT 'Quantidade entrada na área de trocas/avarias',
  `quantidade_saida` decimal(12,2) NOT NULL COMMENT 'Quantidade baixada (coleta pelo fornecedor, bonificação ou descarte)',
  `estoque_atual` decimal(12,2) NOT NULL COMMENT 'Saldo resultante após a movimentação',
  `custo_unitario` decimal(12,2) NOT NULL COMMENT 'Custo unitário com impostos na data do evento (R$)',
  `custo_total` decimal(12,2) NOT NULL COMMENT 'Impacto financeiro total da movimentação (R$)',
  `motivo` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Origem/motivo (ex: Extrato Diario, Balanco Fisico Mensal, Vencimento, Avaria)',
  PRIMARY KEY (`pk_transacao_hash`),
  KEY `fk_produto` (`fk_produto`),
  KEY `fk_loja` (`fk_loja`),
  CONSTRAINT `fato_movimentacao_ibfk_1` FOREIGN KEY (`fk_produto`) REFERENCES `dim_produtos` (`pk_produto`),
  CONSTRAINT `fato_movimentacao_ibfk_2` FOREIGN KEY (`fk_loja`) REFERENCES `dim_lojas` (`pk_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Movimentações granulares de entrada/saída de trocas e balanço físico';


-- ############################################################################
-- BANCO 04: orcamento (MySQL 8.0)
-- Finalidade : Controle Semanal de Orçamento de Compras (Open-to-Buy / OTB),
--              acompanhando Venda Semanal, CMV, Participação de CMV e saldo
--              disponível de compra por Loja, Mercadológico e Comprador.
-- Pipelines  : orcamento-excel-vba-python/script_orcamento.py | orcamento.xlsm
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `orcamento`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_general_ci;

USE `orcamento`;

-- 4.1 Dimensão Comprador
CREATE TABLE IF NOT EXISTS `dim_comprador` (
  `PK_Comprador` int NOT NULL AUTO_INCREMENT COMMENT 'Surrogate Key do comprador no banco de orçamento',
  `Id_Comprador` int NOT NULL COMMENT 'Código de negócio do comprador na planilha matriz de orçamento',
  `Nome_Comprador` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome do comprador titular da carteira de compras',
  PRIMARY KEY (`PK_Comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Dimensão de compradores titulares de verba orçamentária semanal';

-- 4.2 Dimensão Loja
CREATE TABLE IF NOT EXISTS `dim_loja` (
  `PK_Loja` int NOT NULL AUTO_INCREMENT COMMENT 'Surrogate Key da loja',
  `Codigo_Loja` smallint NOT NULL COMMENT 'Código numérico corporativo da filial (1 a 4)',
  `Nome_Loja` varchar(50) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome da loja (MATRIZ, MERCADAO, FRANCISCANOS, MERCADINHO)',
  PRIMARY KEY (`PK_Loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Unidades de negócio com orçamento de compras independente';

-- 4.3 Dimensão Mercadológico
CREATE TABLE IF NOT EXISTS `dim_mercadologico` (
  `PK_Mercadologico` int NOT NULL AUTO_INCREMENT COMMENT 'Surrogate Key do setor mercadológico',
  `Id_Mercadologico` int NOT NULL COMMENT 'Código original do mercadológico no ERP/planilha',
  `Nome_Mercadologico` varchar(100) COLLATE utf8mb4_general_ci NOT NULL COMMENT 'Nome da seção mercadológica orçada',
  PRIMARY KEY (`PK_Mercadologico`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Departamentos/seções mercadológicas controladas no Open-to-Buy';

-- 4.4 Dimensão Tempo Semanal (Semanas Comerciais 1 a 5 dentro do Mês)
CREATE TABLE IF NOT EXISTS `dim_tempo` (
  `PK_Tempo` int NOT NULL AUTO_INCREMENT COMMENT 'Surrogate Key da janela semanal',
  `Data_Inicio_Semana` date NOT NULL COMMENT 'Data inicial do recorte semanal',
  `Data_Fim_Semana` date NOT NULL COMMENT 'Data final do recorte semanal',
  `Ano` smallint NOT NULL COMMENT 'Ano de competência',
  `Mes` tinyint NOT NULL COMMENT 'Mês de competência (1 a 12)',
  `Nome_Mes` varchar(20) COLLATE utf8mb4_general_ci DEFAULT NULL COMMENT 'Nome do mês em português',
  `AnoMes` char(6) COLLATE utf8mb4_general_ci DEFAULT NULL COMMENT 'Chave AnoMes compacta (AAAAMM)',
  `Numero_Semana` tinyint NOT NULL COMMENT 'Índice da semana comercial dentro do mês (1 a 5)',
  `Descricao_Semana` varchar(50) COLLATE utf8mb4_general_ci DEFAULT NULL COMMENT 'Rótulo amigável (ex: 1ª Semana Abril/2026)',
  PRIMARY KEY (`PK_Tempo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Calendário semanal comercial para distribuição de verba de compras';

-- 4.5 Fato Orçamento de Compras Semanal (Grão: Semana x Loja x Mercadológico x Comprador)
CREATE TABLE IF NOT EXISTS `fato_orcamentocompras` (
  `PK_Fato` bigint NOT NULL AUTO_INCREMENT COMMENT 'Identificador único do registro fato',
  `FK_Tempo` int NOT NULL COMMENT 'FK para dim_tempo (semana comercial)',
  `FK_Loja` int NOT NULL COMMENT 'FK para dim_loja',
  `FK_Mercadologico` int NOT NULL COMMENT 'FK para dim_mercadologico',
  `FK_Comprador` int NOT NULL COMMENT 'FK para dim_comprador',
  `Margem_Percentual` decimal(5,3) DEFAULT NULL COMMENT 'Margem bruta meta da categoria (fração decimal, ex: 0.225 = 22,5%)',
  `Complemento_Margem` decimal(5,3) DEFAULT NULL COMMENT 'Fator de custo / mark-down complementar (1 - Margem_Percentual)',
  `Orcamento_Compras_Total` decimal(18,2) DEFAULT NULL COMMENT 'Orçamento total mensal de compras da categoria na loja (R$)',
  `Total_CMV_Periodo` decimal(18,2) DEFAULT NULL COMMENT 'Soma do CMV acumulado no período mensal (R$)',
  `Total_Orcamento_Periodo` decimal(18,2) DEFAULT NULL COMMENT 'Orçamento consolidado de referência do período (R$)',
  `Total_Compra_Semanal` decimal(18,2) DEFAULT NULL COMMENT 'Total de compras acumuladas nas semanas (R$)',
  `Tipo_Semana` tinyint NOT NULL COMMENT 'Código do tipo/número de semana processada (1..5)',
  `Venda_Semana` decimal(18,2) DEFAULT NULL COMMENT 'Venda realizada/projetada na semana específica (R$)',
  `CMV_Semana` decimal(18,2) DEFAULT NULL COMMENT 'Custo da Mercadoria Vendida na semana (Venda_Semana * Complemento_Margem)',
  `Part_CMV_Semana` decimal(9,6) DEFAULT NULL COMMENT 'Peso percentual do CMV da semana sobre o CMV total do mês',
  `Meta_Orcamento_Semana` decimal(18,2) DEFAULT NULL COMMENT 'Cota liberada de compra na semana (R$)',
  `Compra_Realizada_Semana` decimal(18,2) DEFAULT NULL COMMENT 'Pedidos/entradas efetivamente comprados na semana (R$)',
  `Diferenca_Meta_Compra` decimal(18,2) DEFAULT NULL COMMENT 'Saldo de verba semanal: Meta_Orcamento_Semana - Compra_Realizada_Semana (positivo=sobra, negativo=estouro)',
  `Percentual_Execucao_Meta` decimal(9,6) DEFAULT NULL COMMENT 'Taxa de consumo do orçamento semanal (Compra_Realizada_Semana / Meta_Orcamento_Semana)',
  PRIMARY KEY (`PK_Fato`),
  UNIQUE KEY `UQ_Fato_BusinessKey` (`FK_Tempo`, `FK_Loja`, `FK_Mercadologico`, `FK_Comprador`),
  KEY `FK_Fato_Mercadologico` (`FK_Mercadologico`),
  KEY `IX_Fato_Loja_Mercadologico_Tempo` (`FK_Loja`, `FK_Mercadologico`, `FK_Tempo`),
  KEY `IX_Fato_Comprador_Tempo` (`FK_Comprador`, `FK_Tempo`),
  KEY `IX_Fato_Tempo` (`FK_Tempo`),
  CONSTRAINT `FK_Fato_Comprador` FOREIGN KEY (`FK_Comprador`) REFERENCES `dim_comprador` (`PK_Comprador`),
  CONSTRAINT `FK_Fato_Loja` FOREIGN KEY (`FK_Loja`) REFERENCES `dim_loja` (`PK_Loja`),
  CONSTRAINT `FK_Fato_Mercadologico` FOREIGN KEY (`FK_Mercadologico`) REFERENCES `dim_mercadologico` (`PK_Mercadologico`),
  CONSTRAINT `FK_Fato_Tempo` FOREIGN KEY (`FK_Tempo`) REFERENCES `dim_tempo` (`PK_Tempo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
  COMMENT='Fato semanal de planejamento e execução do orçamento de compras (Open-to-Buy)';


-- ############################################################################
-- BANCO 05: mix_ofertas (MySQL 8.0)
-- Finalidade : Plataforma Colaborativa de Planejamento de Encartes, Tabloides
--              e Ofertas de App (gestão de cotas por comprador, aprovação de
--              itens extras, precificação promocional, sell-out e auditoria).
-- Aplicações : Mix-de-ofertas-app | sistema-ofertas-mix (ofertas_mysql.py)
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `mix_ofertas`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `mix_ofertas`;

-- 5.1 Configurações Globais do Aplicativo
CREATE TABLE IF NOT EXISTS `app_config` (
  `chave` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome da chave de configuração do sistema',
  `valor` text COLLATE utf8mb4_unicode_ci COMMENT 'Valor serializado (texto/JSON) do parâmetro global',
  `atualizado_em` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Última atualização do parâmetro',
  PRIMARY KEY (`chave`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Parâmetros gerais de configuração do aplicativo Mix de Ofertas';

-- 5.2 Cabeçalho de Campanhas Promocionais / Encartes
CREATE TABLE IF NOT EXISTS `campanhas` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID/identificador textual único da campanha',
  `nome` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Título comercial da campanha/encarte',
  `tipo` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Modalidade (ex: Fim de Semana, Quinzenal, Hortifruti, Açougue, Dezão)',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT 'ativa' COMMENT 'Ciclo de vida: ativa, encerrada, rascunho, arquivada',
  `periodo` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição textual da vigência promocional',
  `data_inicio` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Data inicial de validade da oferta',
  `data_fim` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Data final de validade da oferta',
  `observacoes` text COLLATE utf8mb4_unicode_ci COMMENT 'Diretrizes comerciais e instruções de marketing da campanha',
  `criado_em` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Data/hora de abertura da campanha',
  `atualizado_em` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Data/hora da última alteração',
  PRIMARY KEY (`id`),
  KEY `idx_status` (`status`),
  KEY `idx_tipo` (`tipo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Cadastro mestre de campanhas promocionais, encartes e ofertas';

-- 5.3 Itens Selecionados na Campanha
CREATE TABLE IF NOT EXISTS `campanha_itens` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID único da linha de item na campanha',
  `campanha_id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'FK para campanhas.id (exclusão em cascata)',
  `tipo_linha` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'produto' COMMENT 'Tipo de registro na grade (produto ou cabecalho/divisor)',
  `nome_categoria` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Agrupamento visual/editorial no encarte',
  `mercadologico` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Setor mercadológico para cômputo de cota',
  `parte` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT 'divulgacao' COMMENT 'Alocação da cota: divulgacao (encarte externo) ou interna (lâmina/loja)',
  `ordem` int NOT NULL DEFAULT '0' COMMENT 'Ordem de exibição na grade da campanha',
  `linha` int DEFAULT NULL COMMENT 'Número da linha original de importação/layout',
  `codigo` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código PLU do produto ofertado',
  `descricao` text COLLATE utf8mb4_unicode_ci COMMENT 'Descrição comercial do produto para arte/cartazeamento',
  `custo` decimal(12,2) DEFAULT NULL COMMENT 'Custo unitário de reposição/negociação (R$)',
  `preco_oferta` decimal(12,2) DEFAULT NULL COMMENT 'Preço promocional aberto na loja/tabloide (R$)',
  `preco_app` decimal(12,2) DEFAULT NULL COMMENT 'Preço exclusivo no clube de descontos / aplicativo (R$)',
  `observacao` text COLLATE utf8mb4_unicode_ci COMMENT 'Limites por CPF, mecânica leve-pague ou observações de arte',
  `destaque` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT ' Selo especial: capa, app, dezao, box, normal',
  `classificacao_mix` int DEFAULT NULL COMMENT 'Classificação estratégica do item no mix',
  `sellout` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Acordo de verba de sell-out / rebaixa negociada com fornecedor',
  `criado_por` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Login do comprador que inseriu o item',
  `criado_em` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Timestamp de inclusão',
  `familia` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código/nome da família de produtos (agrupamento de sabores/variações)',
  `atualizado_em` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Timestamp da última edição',
  `atualizado_por` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Último usuário que alterou preço/dados do item',
  PRIMARY KEY (`id`),
  KEY `idx_camp` (`campanha_id`),
  KEY `idx_camp_merc` (`campanha_id`, `mercadologico`),
  KEY `idx_camp_fam` (`campanha_id`, `familia`),
  CONSTRAINT `fk_item_camp` FOREIGN KEY (`campanha_id`) REFERENCES `campanhas` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Grade detalhada de produtos, preços promocionais e sell-out por campanha';

-- 5.4 Parâmetros de Cotas por Tipo de Campanha e Mercadológico
CREATE TABLE IF NOT EXISTS `parametros` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do parâmetro de cota',
  `tipo` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Tipo de campanha ao qual a regra se aplica',
  `mercadologico` varchar(160) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Setor mercadológico regulado',
  `comprador` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Comprador responsável pela cota',
  `meta_divulgacao` int DEFAULT '0' COMMENT 'Quantidade meta de itens em divulgação externa (encarte)',
  `meta_interna` int DEFAULT NULL COMMENT 'Quantidade meta de itens em oferta interna',
  `extra_div` int DEFAULT '0' COMMENT 'Vagas extras permanentes liberadas em divulgação',
  `extra_int` int DEFAULT '0' COMMENT 'Vagas extras permanentes liberadas em oferta interna',
  `ordem` int DEFAULT '0' COMMENT 'Ordem de apresentação do setor na tela',
  PRIMARY KEY (`id`),
  KEY `idx_tipo` (`tipo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Parametrização de cotas de itens por setor e comprador em cada tipo de encarte';

-- 5.5 Parâmetros Globais de Pool e Destaques por Tipo de Campanha
CREATE TABLE IF NOT EXISTS `parametros_pool` (
  `tipo` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Tipo da campanha (PK)',
  `pool_interna` int DEFAULT NULL COMMENT 'Bolsa compartilhada (pool) de itens internos entre setores',
  `extra_pool` int DEFAULT '0' COMMENT 'Adicional liberado para o pool interno',
  `capa_max` int DEFAULT '16' COMMENT 'Limite máximo de itens destacados na capa do encarte',
  `app_max` int DEFAULT '5' COMMENT 'Limite máximo de super-ofertas exclusivas de App',
  `dezao_max` int NOT NULL DEFAULT '10' COMMENT 'Limite máximo de itens com mecânica Dezão',
  PRIMARY KEY (`tipo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Limites globais de capa, aplicativo, dezão e pool compartilhado por tipo de campanha';

-- 5.6 Pedidos de Autorização de Vagas Extras (Workflow Comprador -> Gestor/Admin)
CREATE TABLE IF NOT EXISTS `pedidos_autorizacao` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID do pedido de autorização',
  `campanha_id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Campanha alvo da solicitação',
  `tipo` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Tipo da solicitação de limite extra',
  `mercadologico` varchar(160) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Mercadológico solicitante',
  `parte` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Alocação solicitada: divulgacao ou interna',
  `comprador` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Comprador solicitante',
  `quantidade` int DEFAULT '1' COMMENT 'Quantidade de slots adicionais solicitados',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT 'pendente' COMMENT 'Status: pendente, aprovado, recusado',
  `criado_em` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Data/hora do pedido',
  `permanente` tinyint(1) NOT NULL DEFAULT '0' COMMENT '1=Altera o parâmetro fixo futuro; 0=Válido apenas para a campanha atual',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Solicitações de ampliação de cota de ofertas submetidas à diretoria/marketing';

-- 5.7 Base de Produtos Sincronizada do ERP (~29.856 SKUs ativos para oferta)
CREATE TABLE IF NOT EXISTS `produtos` (
  `codigo` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código PLU do produto no ERP',
  `descricao` text COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição comercial do produto',
  `mercadologico` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT 'Geral' COMMENT 'Classificação mercadológica textual',
  `preco_custo` decimal(12,2) DEFAULT NULL COMMENT 'Último custo unitário no ERP (R$)',
  `preco_venda` decimal(12,2) DEFAULT NULL COMMENT 'Preço regular de gôndola atual (R$)',
  `criado_em` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Data de carga/sincronização do produto',
  `familia` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Identificador de família comercial (itens com mesmo preço promocional)',
  PRIMARY KEY (`codigo`),
  KEY `idx_desc` (`descricao`(120)),
  KEY `idx_merc` (`mercadologico`),
  KEY `idx_familia` (`familia`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Base de consulta rápida de produtos, custos, preços regulares e famílias';

-- 5.8 Usuários do Sistema Mix de Ofertas
CREATE TABLE IF NOT EXISTS `usuarios` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID do usuário',
  `usuario` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Login único do usuário',
  `nome` varchar(160) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome completo de exibição',
  `senha` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Hash/credencial de autenticação',
  `cargo` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Cargo funcional (ex: Comprador, Marketing, Diretor)',
  `role` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'comprador' COMMENT 'Papel de permissão: admin, marketing, comprador, visualizador',
  `ativo` tinyint DEFAULT '1' COMMENT '1=Ativo, 0=Desativado',
  `email` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'E-mail corporativo',
  PRIMARY KEY (`id`),
  UNIQUE KEY `usuario` (`usuario`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Usuários habilitados na plataforma colaborativa Mix de Ofertas';

-- 5.9 Central de Notificações em Tempo Real
CREATE TABLE IF NOT EXISTS `notificacoes` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID da notificação',
  `destinatario` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Login do destinatário',
  `remetente` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Login do usuário que originou o evento',
  `campanha_id` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Campanha relacionada',
  `item_id` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Item alterado relacionado',
  `item_desc` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Descrição rápida do item alterado',
  `campo` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Campo modificado (ex: preco_oferta, destaque)',
  `valor_antes` text COLLATE utf8mb4_unicode_ci COMMENT 'Valor anterior à edição',
  `valor_depois` text COLLATE utf8mb4_unicode_ci COMMENT 'Novo valor gravado',
  `tipo` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'edicao' COMMENT 'Categoria do alerta (edicao, aprovacao, sistema)',
  `mensagem` text COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Texto completo exibido no sino de notificações',
  `lida` tinyint(1) NOT NULL DEFAULT '0' COMMENT 'Flag de leitura (0=Não lida, 1=Lida)',
  `criado_em` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Data/hora do disparo',
  PRIMARY KEY (`id`),
  KEY `idx_dest` (`destinatario`, `lida`, `criado_em`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Fila de notificações internas sobre alterações de preços, cotas e aprovações';

-- 5.10 Trilha de Auditoria Detalhada (Audit Trail)
CREATE TABLE IF NOT EXISTS `log_atividades` (
  `id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'UUID do evento auditado',
  `quando` datetime DEFAULT CURRENT_TIMESTAMP COMMENT 'Data e hora exata da ação',
  `usuario` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Login do autor',
  `usuario_nome` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Nome do autor no momento da ação',
  `acao` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Verbo da operação (criar, editar, excluir, aprovar, exportar)',
  `alvo` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Entidade afetada (campanha, item, parametro, usuario)',
  `campanha_id` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'ID da campanha afetada',
  `campanha_nome` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Nome da campanha afetada',
  `item_codigo` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Código PLU do item afetado',
  `item_desc` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Descrição do item afetado',
  `mercadologico` varchar(160) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Mercadológico associado',
  `campo` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Atributo específico alterado',
  `antes` text COLLATE utf8mb4_unicode_ci COMMENT 'Snapshot do valor anterior',
  `depois` text COLLATE utf8mb4_unicode_ci COMMENT 'Snapshot do valor novo',
  `detalhe` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT 'Resumo complementar da operação',
  PRIMARY KEY (`id`),
  KEY `idx_quando` (`quando`),
  KEY `idx_log_user` (`usuario`),
  KEY `idx_log_camp` (`campanha_id`),
  KEY `idx_log_acao` (`acao`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Histórico imutável de auditoria de todas as ações realizadas no Mix de Ofertas';


-- ############################################################################
-- BANCO 06: sav (MySQL 8.0 | Espelho Dev SQLite: Projetos/sav/backend/sav_dev.db)
-- Finalidade : Sistema de Auditoria de Vencimentos (SAV) — Rastreabilidade de
--              validade por lote e endereço físico (loja/aéreo/depósito),
--              cálculo preditivo de escoamento antes do vencimento com base na
--              média diária de vendas, tratativa comercial (rebaixa/troca) e
--              listas operacionais (falta, estoque negativo e sugestão).
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `sav`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `sav`;

-- 6.1 Sedes / Filiais Auditadas
CREATE TABLE IF NOT EXISTS `sede` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da sede/loja',
  `codigo` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código curto único da unidade (ex: MATRIZ, BACANA, FRANCISCANOS, MERCADINHO)',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome completo da filial',
  `ativo` tinyint(1) NOT NULL COMMENT '1=Unidade ativa para auditoria, 0=Inativa',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  UNIQUE KEY `ix_sede_codigo` (`codigo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Unidades físicas (lojas/CD) monitoradas pelo SAV';

-- 6.2 Compradores Responsáveis por Devolutiva de Vencimento
CREATE TABLE IF NOT EXISTS `comprador` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do comprador no SAV',
  `codigo` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código externo do comprador no ERP',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do comprador',
  `ativo` tinyint(1) NOT NULL COMMENT 'Flag de comprador em exercício',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Data de cadastro',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Data de atualização',
  PRIMARY KEY (`id`),
  KEY `ix_comprador_codigo` (`codigo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Compradores que recebem alertas de lotes críticos para ação comercial';

-- 6.3 Usuários do SAV (Auditores de Loja, Compradores, Controle e Admin)
CREATE TABLE IF NOT EXISTS `usuario` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do usuário SAV',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome completo',
  `email` varchar(180) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'E-mail único de login',
  `senha_hash` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Hash bcrypt/argon2 da senha',
  `papel` enum('AUDITOR','COMPRADOR','CONTROLE','ADMIN') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Perfil de acesso RBAC no SAV',
  `ativo` tinyint(1) NOT NULL COMMENT '1=Ativo, 0=Bloqueado',
  `sede_id` int DEFAULT NULL COMMENT 'Filial padrão de lotação do auditor',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  `comprador_id` int DEFAULT NULL COMMENT 'Vínculo opcional com a tabela comprador quando papel=COMPRADOR',
  PRIMARY KEY (`id`),
  UNIQUE KEY `ix_usuario_email` (`email`),
  KEY `sede_id` (`sede_id`),
  CONSTRAINT `usuario_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Usuários operacionais e gestores do Sistema de Auditoria de Vencimentos';

-- 6.4 Setores Mercadológicos
CREATE TABLE IF NOT EXISTS `setor_mercadologico` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do setor no SAV',
  `codigo` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código mercadológico no ERP',
  `nome` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição do setor',
  `comprador_id` int DEFAULT NULL COMMENT 'FK para comprador titular',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `comprador_id` (`comprador_id`),
  KEY `ix_setor_mercadologico_codigo` (`codigo`),
  CONSTRAINT `setor_mercadologico_ibfk_1` FOREIGN KEY (`comprador_id`) REFERENCES `comprador` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Setores mercadológicos mapeados para roteamento automático de vencimentos ao comprador';

-- 6.5 Fornecedores (~2.504 fornecedores importados do ERP VR)
CREATE TABLE IF NOT EXISTS `fornecedor` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do fornecedor',
  `codigo` varchar(30) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código do fornecedor no ERP VR',
  `nome` varchar(160) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Razão social / nome fantasia do fornecedor',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `ix_fornecedor_codigo` (`codigo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Cadastro de fornecedores vinculado aos lotes de estoque para acordos de troca';

-- 6.6 Catálogo de Produtos Auditáveis
CREATE TABLE IF NOT EXISTS `produto` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Surrogate Key do produto no SAV',
  `cod_interno` varchar(30) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código PLU interno no ERP VR',
  `descricao` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição do item',
  `setor_id` int DEFAULT NULL COMMENT 'FK para setor_mercadologico',
  `comprador_id` int DEFAULT NULL COMMENT 'FK direta opcional para comprador responsável',
  `ativo` tinyint(1) NOT NULL COMMENT '1=Produto ativo em linha, 0=Fora de linha',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `setor_id` (`setor_id`),
  KEY `comprador_id` (`comprador_id`),
  KEY `ix_produto_cod_interno` (`cod_interno`),
  CONSTRAINT `produto_ibfk_1` FOREIGN KEY (`setor_id`) REFERENCES `setor_mercadologico` (`id`),
  CONSTRAINT `produto_ibfk_2` FOREIGN KEY (`comprador_id`) REFERENCES `comprador` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Produtos sujeitos à auditoria de validade e ruptura';

-- 6.7 Códigos de Barras (EAN / GTIN por Produto - relação N:1 com produto)
CREATE TABLE IF NOT EXISTS `produto_barras` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do vínculo EAN',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `cod_barras` varchar(30) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código EAN/GTIN único para leitura via coletor/câmera em loja',
  PRIMARY KEY (`id`),
  UNIQUE KEY `ix_produto_barras_cod_barras` (`cod_barras`),
  KEY `ix_produto_barras_produto_id` (`produto_id`),
  CONSTRAINT `produto_barras_ibfk_1` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Mapeamento de múltiplos códigos de barras (EAN/GTIN) por SKU para bipagem em loja';

-- 6.8 Endereçamento Físico (Gôndola, Aéreo, Caixa, Rack, Depósito)
CREATE TABLE IF NOT EXISTS `localizacao` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da localização física',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `tipo` enum('LOJA','AEREO','CAIXA','RACK','DEPOSITO') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Tipo de endereço de armazenagem/exposição',
  `codigo` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Código curto do endereço (ex: CORR-03-A2, DEP-CAMARA-01)',
  `endereco` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição detalhada da localização',
  `ativo` tinyint(1) NOT NULL COMMENT '1=Endereço ativo, 0=Inativo',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `ix_localizacao_codigo` (`codigo`),
  KEY `ix_localizacao_sede_id` (`sede_id`),
  CONSTRAINT `localizacao_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Endereços físicos de armazenagem e área de vendas por filial';

-- 6.9 Saldo de Estoque por Lote e Data de Validade (FEFO - First Expired, First Out)
CREATE TABLE IF NOT EXISTS `lote_estoque` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do lote em estoque',
  `id_consolidado` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Chave composta textual de rastreamento rápido',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `localizacao_id` int DEFAULT NULL COMMENT 'FK para localizacao.id',
  `fornecedor_id` int DEFAULT NULL COMMENT 'FK para fornecedor.id de origem do lote',
  `lote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código impresso do lote industrial',
  `data_validade` date DEFAULT NULL COMMENT 'Data de vencimento estampada na embalagem',
  `saldo` float NOT NULL COMMENT 'Quantidade física atual remanescente neste lote/endereço',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_lote_negocio` (`produto_id`, `sede_id`, `localizacao_id`, `lote`, `data_validade`),
  KEY `localizacao_id` (`localizacao_id`),
  KEY `fornecedor_id` (`fornecedor_id`),
  KEY `ix_lote_estoque_id_consolidado` (`id_consolidado`),
  KEY `ix_lote_estoque_sede_id` (`sede_id`),
  KEY `ix_lote_estoque_data_validade` (`data_validade`),
  KEY `ix_lote_estoque_produto_id` (`produto_id`),
  CONSTRAINT `lote_estoque_ibfk_1` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `lote_estoque_ibfk_2` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `lote_estoque_ibfk_3` FOREIGN KEY (`localizacao_id`) REFERENCES `localizacao` (`id`),
  CONSTRAINT `lote_estoque_ibfk_4` FOREIGN KEY (`fornecedor_id`) REFERENCES `fornecedor` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Controle de saldo físico por lote e validade (base FEFO)';

-- 6.10 Estoque Contábil / Sistêmico Importado do ERP VR
CREATE TABLE IF NOT EXISTS `estoque_sistema` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do snapshot de estoque ERP',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `quantidade` float NOT NULL COMMENT 'Saldo contábil registrado no ERP VR',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Data/hora da última carga de estoque VR',
  PRIMARY KEY (`id`),
  KEY `ix_estoque_sistema_produto_id` (`produto_id`),
  KEY `ix_estoque_sistema_sede_id` (`sede_id`),
  CONSTRAINT `estoque_sistema_ibfk_1` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `estoque_sistema_ibfk_2` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Posição de estoque contábil do ERP VR para confronto com estoque físico';

-- 6.11 Histórico de Giro de Vendas (Base para Previsão de Escoamento antes do Vencimento)
CREATE TABLE IF NOT EXISTS `venda_historico` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do histórico de giro',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `periodo_inicio` date DEFAULT NULL COMMENT 'Início da janela móvel analisada (ex: últimos 90 dias)',
  `periodo_fim` date DEFAULT NULL COMMENT 'Fim da janela móvel analisada',
  `qtd_vendida` float NOT NULL COMMENT 'Volume total vendido na janela histórica',
  `media_venda_dia` float NOT NULL COMMENT 'Venda média diária (VMD = qtd_vendida / dias da janela)',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp do cálculo de VMD',
  PRIMARY KEY (`id`),
  KEY `ix_venda_historico_produto_id` (`produto_id`),
  KEY `ix_venda_historico_sede_id` (`sede_id`),
  CONSTRAINT `venda_historico_ibfk_1` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `venda_historico_ibfk_2` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Giro histórico e Venda Média Diária (VMD) por SKU e filial';

-- 6.12 Cabeçalho de Sessão de Auditoria de Vencimentos em Loja
CREATE TABLE IF NOT EXISTS `auditoria` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da sessão de auditoria',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id auditada',
  `data` date NOT NULL DEFAULT (curdate()) COMMENT 'Data de realização da ronda de auditoria',
  `responsavel_id` int DEFAULT NULL COMMENT 'FK para usuario.id (auditor de prevenção/qualidade)',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de abertura',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `responsavel_id` (`responsavel_id`),
  KEY `ix_auditoria_sede_id` (`sede_id`),
  CONSTRAINT `auditoria_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `auditoria_ibfk_2` FOREIGN KEY (`responsavel_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Sessões diárias/semanais de inspeção física de validade nas lojas';

-- 6.13 Itens Inspecionados na Auditoria e Cálculo Preditivo de Risco de Perda
CREATE TABLE IF NOT EXISTS `auditoria_item` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do item inspecionado',
  `auditoria_id` int NOT NULL COMMENT 'FK para auditoria.id',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `localizacao_id` int DEFAULT NULL COMMENT 'FK para localizacao.id onde o lote foi encontrado',
  `lote_estoque_id` int DEFAULT NULL COMMENT 'FK para lote_estoque.id',
  `lote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Número do lote inspecionado',
  `data_validade` date DEFAULT NULL COMMENT 'Data de validade verificada fisicamente',
  `quantidade` float NOT NULL COMMENT 'Quantidade física contada com aquela validade',
  `dias_ate_vencimento` int DEFAULT NULL COMMENT 'Shelf-life residual em dias (data_validade - data_auditoria)',
  `media_venda_dia` float NOT NULL COMMENT 'VMD vigente no momento da auditoria',
  `qtd_venda_prevista` float DEFAULT NULL COMMENT 'Volume estimado de venda natural até vencer (dias_ate_vencimento * media_venda_dia)',
  `data_prevista_venda` date DEFAULT NULL COMMENT 'Data estimada de esgotamento total do lote mantido o giro atual',
  `probabilidade_venda` int DEFAULT NULL COMMENT 'Score percentual (0 a 100%) de giro integral antes do vencimento',
  `status` enum('SEM_STATUS','CORRETO','AGUARDAR','REBAIXADO','TROCA','PERDA','VENCIDO') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Estágio operacional da tratativa do lote',
  `devolutiva_comprador` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Orientação direta do comprador (ex: Rebaixar 30%, Recolher p/ troca)',
  `comprador_id` int DEFAULT NULL COMMENT 'FK para comprador.id responsável',
  `data_preenchimento` datetime NOT NULL DEFAULT (now()) COMMENT 'Data/hora da coleta em loja',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  `mov_entrada_id` int DEFAULT NULL COMMENT 'Referência opcional à entrada original do lote',
  `data_entrada` date DEFAULT NULL COMMENT 'Data em que a mercadoria entrou na loja',
  PRIMARY KEY (`id`),
  KEY `localizacao_id` (`localizacao_id`),
  KEY `lote_estoque_id` (`lote_estoque_id`),
  KEY `comprador_id` (`comprador_id`),
  KEY `ix_auditoria_item_auditoria_id` (`auditoria_id`),
  KEY `ix_auditoria_item_status` (`status`),
  KEY `ix_auditoria_item_produto_id` (`produto_id`),
  KEY `ix_auditoria_item_data_validade` (`data_validade`),
  CONSTRAINT `auditoria_item_ibfk_1` FOREIGN KEY (`auditoria_id`) REFERENCES `auditoria` (`id`),
  CONSTRAINT `auditoria_item_ibfk_2` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `auditoria_item_ibfk_3` FOREIGN KEY (`localizacao_id`) REFERENCES `localizacao` (`id`),
  CONSTRAINT `auditoria_item_ibfk_4` FOREIGN KEY (`lote_estoque_id`) REFERENCES `lote_estoque` (`id`),
  CONSTRAINT `auditoria_item_ibfk_5` FOREIGN KEY (`comprador_id`) REFERENCES `comprador` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Itens auditados com projeção matemática de escoamento e status de ação comercial';

-- 6.14 Histórico Estruturado de Retornos Comerciais sobre Itens Críticos
CREATE TABLE IF NOT EXISTS `retorno_comercial` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do retorno comercial',
  `auditoria_item_id` int DEFAULT NULL COMMENT 'FK para auditoria_item.id',
  `comprador_id` int DEFAULT NULL COMMENT 'FK para comprador.id autor da resposta',
  `motivo` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Classificação da decisão comercial',
  `resposta` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Detalhamento da ação (desconto, transferência entre lojas, acordo de troca)',
  `data` date DEFAULT NULL COMMENT 'Data da tratativa comercial',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `comprador_id` (`comprador_id`),
  KEY `ix_retorno_comercial_auditoria_item_id` (`auditoria_item_id`),
  CONSTRAINT `retorno_comercial_ibfk_1` FOREIGN KEY (`auditoria_item_id`) REFERENCES `auditoria_item` (`id`),
  CONSTRAINT `retorno_comercial_ibfk_2` FOREIGN KEY (`comprador_id`) REFERENCES `comprador` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Respostas formais do time comercial para mitigação de perdas por vencimento';

-- 6.15 Movimentação de Entrada de Lotes
CREATE TABLE IF NOT EXISTS `mov_entrada` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da entrada de lote',
  `id_entrada` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código externo/identificador da nota ou lote de entrada',
  `lote_estoque_id` int DEFAULT NULL COMMENT 'FK para lote_estoque.id alimentado',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `localizacao_id` int DEFAULT NULL COMMENT 'FK para localizacao.id inicial',
  `fornecedor_id` int DEFAULT NULL COMMENT 'FK para fornecedor.id',
  `lote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Lote recebido',
  `data_validade` date DEFAULT NULL COMMENT 'Validade do lote recebido',
  `quantidade` float NOT NULL COMMENT 'Quantidade entrada',
  `data_entrada` date DEFAULT NULL COMMENT 'Data física do recebimento',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id que registrou a entrada',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `lote_estoque_id` (`lote_estoque_id`),
  KEY `localizacao_id` (`localizacao_id`),
  KEY `fornecedor_id` (`fornecedor_id`),
  KEY `usuario_id` (`usuario_id`),
  KEY `ix_mov_entrada_id_entrada` (`id_entrada`),
  KEY `ix_mov_entrada_sede_id` (`sede_id`),
  KEY `ix_mov_entrada_produto_id` (`produto_id`),
  CONSTRAINT `mov_entrada_ibfk_1` FOREIGN KEY (`lote_estoque_id`) REFERENCES `lote_estoque` (`id`),
  CONSTRAINT `mov_entrada_ibfk_2` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `mov_entrada_ibfk_3` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `mov_entrada_ibfk_4` FOREIGN KEY (`localizacao_id`) REFERENCES `localizacao` (`id`),
  CONSTRAINT `mov_entrada_ibfk_5` FOREIGN KEY (`fornecedor_id`) REFERENCES `fornecedor` (`id`),
  CONSTRAINT `mov_entrada_ibfk_6` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Registro de entradas de mercadorias com rastreio de validade desde o recebimento';

-- 6.16 Movimentação de Saída / Baixa de Lotes
CREATE TABLE IF NOT EXISTS `mov_saida` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da saída de lote',
  `id_saida` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Identificador externo da baixa/transferência',
  `entrada_id` int DEFAULT NULL COMMENT 'FK opcional para mov_entrada.id de origem',
  `lote_estoque_id` int DEFAULT NULL COMMENT 'FK para lote_estoque.id baixado',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `quantidade` float NOT NULL COMMENT 'Quantidade baixada do lote',
  `destino` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Destino da mercadoria (Área de vendas, Outra filial, Troca fornecedor, Descarte)',
  `motivo` varchar(60) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Motivo operacional da saída',
  `data` date DEFAULT NULL COMMENT 'Data efetiva da baixa',
  `observacao` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Observações complementares',
  `origem` enum('AUDITORIA','RECEBIMENTO','TRANSFERENCIA','MANUAL','IMPORT') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Módulo gerador da baixa',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id executor',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `entrada_id` (`entrada_id`),
  KEY `lote_estoque_id` (`lote_estoque_id`),
  KEY `usuario_id` (`usuario_id`),
  KEY `ix_mov_saida_produto_id` (`produto_id`),
  KEY `ix_mov_saida_id_saida` (`id_saida`),
  KEY `ix_mov_saida_sede_id` (`sede_id`),
  CONSTRAINT `mov_saida_ibfk_1` FOREIGN KEY (`entrada_id`) REFERENCES `mov_entrada` (`id`),
  CONSTRAINT `mov_saida_ibfk_2` FOREIGN KEY (`lote_estoque_id`) REFERENCES `lote_estoque` (`id`),
  CONSTRAINT `mov_saida_ibfk_3` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `mov_saida_ibfk_4` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `mov_saida_ibfk_5` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Baixas de lotes por reposição, transferência, devolução ou avaria';

-- 6.17 Ajustes de Inventário por Lote
CREATE TABLE IF NOT EXISTS `mov_ajuste` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do ajuste de saldo',
  `lote_estoque_id` int DEFAULT NULL COMMENT 'FK para lote_estoque.id ajustado',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `diferenca` float NOT NULL COMMENT 'Magnitude da divergência ajustada',
  `operacao` enum('SOMAR','SUBTRAIR') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Sentido do ajuste no saldo do lote',
  `origem` enum('AUDITORIA','RECEBIMENTO','TRANSFERENCIA','MANUAL','IMPORT') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Processo originador do ajuste',
  `motivo` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Justificativa de auditoria',
  `data` date DEFAULT NULL COMMENT 'Data do ajuste',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id responsável',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `lote_estoque_id` (`lote_estoque_id`),
  KEY `usuario_id` (`usuario_id`),
  KEY `ix_mov_ajuste_sede_id` (`sede_id`),
  KEY `ix_mov_ajuste_produto_id` (`produto_id`),
  CONSTRAINT `mov_ajuste_ibfk_1` FOREIGN KEY (`lote_estoque_id`) REFERENCES `lote_estoque` (`id`),
  CONSTRAINT `mov_ajuste_ibfk_2` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `mov_ajuste_ibfk_3` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `mov_ajuste_ibfk_4` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Ajustes positivos e negativos de estoque por lote auditado';

-- 6.18 Alertas Automáticos de Prevenção de Perdas
CREATE TABLE IF NOT EXISTS `alerta` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do alerta',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id afetada',
  `tipo` enum('DATA_CRITICA','ESTOQUE_NEGATIVO','VENCIDO') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Severidade/categoria do alerta',
  `produto_id` int DEFAULT NULL COMMENT 'FK para produto.id',
  `lote_estoque_id` int DEFAULT NULL COMMENT 'FK para lote_estoque.id crítico',
  `mensagem` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição acionável do alerta',
  `resolvido` tinyint(1) NOT NULL COMMENT '0=Pendente de ação, 1=Tratado/encerrado',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de geração automática',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de resolução/atualização',
  PRIMARY KEY (`id`),
  KEY `produto_id` (`produto_id`),
  KEY `lote_estoque_id` (`lote_estoque_id`),
  KEY `ix_alerta_tipo` (`tipo`),
  KEY `ix_alerta_sede_id` (`sede_id`),
  CONSTRAINT `alerta_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `alerta_ibfk_2` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `alerta_ibfk_3` FOREIGN KEY (`lote_estoque_id`) REFERENCES `lote_estoque` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Painel de alertas ativos de produtos vencidos, data crítica e estoque negativo';

-- 6.19 Lista Operacional de Ruptura / Falta em Gôndola
CREATE TABLE IF NOT EXISTS `lista_falta` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do registro de falta',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id onde a ruptura foi detectada',
  `data` date DEFAULT NULL COMMENT 'Data da constatação em gôndola',
  `responsavel_id` int DEFAULT NULL COMMENT 'FK para usuario.id apontador',
  `produto_id` int DEFAULT NULL COMMENT 'FK opcional para produto.id cadastrado',
  `descricao_livre` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição livre caso item não localizado pelo código',
  `comprador_id` int DEFAULT NULL COMMENT 'FK para comprador.id responsável pela reposição',
  `devolutiva_comprador` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Feedback do comercial (ex: Pedido em trânsito, Ruptura indústria)',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de abertura',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  `setor_id` int DEFAULT NULL COMMENT 'Referência ao setor mercadológico',
  PRIMARY KEY (`id`),
  KEY `responsavel_id` (`responsavel_id`),
  KEY `produto_id` (`produto_id`),
  KEY `comprador_id` (`comprador_id`),
  KEY `ix_lista_falta_sede_id` (`sede_id`),
  CONSTRAINT `lista_falta_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `lista_falta_ibfk_2` FOREIGN KEY (`responsavel_id`) REFERENCES `usuario` (`id`),
  CONSTRAINT `lista_falta_ibfk_3` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`),
  CONSTRAINT `lista_falta_ibfk_4` FOREIGN KEY (`comprador_id`) REFERENCES `comprador` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Apontamento em loja de rupturas de gôndola com retorno do comprador';

-- 6.20 Lista de Divergência de Estoque Negativo / Furo de Estoque (VR vs Físico)
CREATE TABLE IF NOT EXISTS `lista_negativa` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da divergência de estoque',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id',
  `produto_id` int NOT NULL COMMENT 'FK para produto.id',
  `vr` float NOT NULL COMMENT 'Saldo apontado no sistema ERP VR (frequentemente negativo)',
  `fisico` float NOT NULL COMMENT 'Contagem física apurada na loja',
  `diferenca` float NOT NULL COMMENT 'Divergência líquida (fisico - vr)',
  `data` date DEFAULT NULL COMMENT 'Data da conferência',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  PRIMARY KEY (`id`),
  KEY `ix_lista_negativa_sede_id` (`sede_id`),
  KEY `ix_lista_negativa_produto_id` (`produto_id`),
  CONSTRAINT `lista_negativa_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `lista_negativa_ibfk_2` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Auditoria de saldos negativos no ERP VR versus estoque físico real';

-- 6.21 Lista de Sugestão de Mix / Novos Produtos Solicitados pelos Clientes
CREATE TABLE IF NOT EXISTS `lista_sugestao` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da sugestão',
  `sede_id` int NOT NULL COMMENT 'FK para sede.id solicitante',
  `data` date DEFAULT NULL COMMENT 'Data do apontamento',
  `responsavel_id` int DEFAULT NULL COMMENT 'FK para usuario.id autor',
  `produto_id` int DEFAULT NULL COMMENT 'FK opcional se produto já possuir cadastro inativo/outra loja',
  `descricao_livre` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Marca/produto demandado pelos clientes na loja',
  `devolutiva_comprador` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Análise de viabilidade do comprador',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de criação',
  `atualizado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp de atualização',
  `setor_id` int DEFAULT NULL COMMENT 'Setor mercadológico sugerido',
  `comprador_id` int DEFAULT NULL COMMENT 'Comprador destinatário',
  PRIMARY KEY (`id`),
  KEY `responsavel_id` (`responsavel_id`),
  KEY `produto_id` (`produto_id`),
  KEY `ix_lista_sugestao_sede_id` (`sede_id`),
  CONSTRAINT `lista_sugestao_ibfk_1` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`),
  CONSTRAINT `lista_sugestao_ibfk_2` FOREIGN KEY (`responsavel_id`) REFERENCES `usuario` (`id`),
  CONSTRAINT `lista_sugestao_ibfk_3` FOREIGN KEY (`produto_id`) REFERENCES `produto` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Canal loja-comercial para sugestão de inclusão de novos itens no sortimento';

-- 6.22 Parâmetros de Configuração Técnica e Regras de Negócio SAV
CREATE TABLE IF NOT EXISTS `configuracao` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do parâmetro',
  `chave` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Identificador único da regra (ex: dias_alerta_critico)',
  `valor` text COLLATE utf8mb4_unicode_ci COMMENT 'Valor parametrizado',
  PRIMARY KEY (`id`),
  UNIQUE KEY `ix_configuracao_chave` (`chave`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Parâmetros dinâmicos de regras de alerta e operação do SAV';

-- 6.23 Log de Importações Batch de Arquivos do ERP VR
CREATE TABLE IF NOT EXISTS `import_log` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do log de carga',
  `tipo` enum('PRODUTOS','ESTOQUE_VR','VENDAS','FORNECEDORES') COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Domínio de dados importado',
  `arquivo` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Nome do arquivo CSV/XLSX processado',
  `linhas_lidas` int NOT NULL COMMENT 'Total de linhas lidas na origem',
  `linhas_gravadas` int NOT NULL COMMENT 'Total de registros inseridos/atualizados com sucesso',
  `erros` int NOT NULL COMMENT 'Quantidade de linhas rejeitadas na validação',
  `detalhe` text COLLATE utf8mb4_unicode_ci COMMENT 'Resumo de mensagens de erro/warnings da carga',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id que disparou a importação',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Data/hora da execução do job',
  PRIMARY KEY (`id`),
  KEY `usuario_id` (`usuario_id`),
  CONSTRAINT `import_log_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Histórico operacional das cargas de sincronização ERP -> SAV';

-- 6.24 Trilha de Auditoria de Dados do SAV
CREATE TABLE IF NOT EXISTS `audit_log` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do evento auditado',
  `entidade` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome da tabela/modelo alterado',
  `entidade_id` int DEFAULT NULL COMMENT 'ID do registro modificado',
  `acao` varchar(30) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Tipo de operação (INSERT, UPDATE, DELETE, LOGIN)',
  `dados_antes` text COLLATE utf8mb4_unicode_ci COMMENT 'JSON com estado anterior do registro',
  `dados_depois` text COLLATE utf8mb4_unicode_ci COMMENT 'JSON com novo estado do registro',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id autor',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp do evento',
  `sede_id` int DEFAULT NULL COMMENT 'Contexto de filial da operação',
  PRIMARY KEY (`id`),
  KEY `usuario_id` (`usuario_id`),
  KEY `ix_audit_log_entidade` (`entidade`),
  KEY `ix_audit_log_entidade_id` (`entidade_id`),
  KEY `ix_audit_log_sede_id` (`sede_id`),
  CONSTRAINT `audit_log_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Trilha de auditoria transacional completa do SAV';

-- 6.25 Log Estruturado de Exceções Backend/Frontend
CREATE TABLE IF NOT EXISTS `error_log` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Chave primária do erro capturado',
  `origem` varchar(10) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Camada de origem (BACKEND ou FRONTEND)',
  `rota` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Endpoint HTTP ou rota da tela',
  `metodo` varchar(10) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Verbo HTTP (GET, POST, PUT, DELETE)',
  `status` int DEFAULT NULL COMMENT 'Código de status HTTP retornado',
  `mensagem` text COLLATE utf8mb4_unicode_ci COMMENT 'Mensagem resumida da exceção',
  `traceback` text COLLATE utf8mb4_unicode_ci COMMENT 'Stack trace completo para diagnóstico',
  `usuario_id` int DEFAULT NULL COMMENT 'FK para usuario.id impactado',
  `sede_id` int DEFAULT NULL COMMENT 'FK para sede.id ativa na sessão',
  `criado_em` datetime NOT NULL DEFAULT (now()) COMMENT 'Timestamp da falha',
  PRIMARY KEY (`id`),
  KEY `usuario_id` (`usuario_id`),
  KEY `ix_error_log_sede_id` (`sede_id`),
  CONSTRAINT `error_log_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuario` (`id`),
  CONSTRAINT `error_log_ibfk_2` FOREIGN KEY (`sede_id`) REFERENCES `sede` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Observabilidade e telemetria de erros da aplicação SAV';


-- ############################################################################
-- BANCO 07: analise_metas (Modelagem SQL oficial de Banco_Analise_Metas.xlsx)
-- Finalidade : Formalização em SQL do banco analítico gerado pelo pipeline
--              Projetos/Analise_metas/gerar_banco_metas.py (extração de PDFs
--              mensais de acompanhamento de metas de Vendas, Compras e Margem).
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `analise_metas`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `analise_metas`;

CREATE TABLE IF NOT EXISTS `fato_base_analise_metas` (
  `id_meta_registro` bigint NOT NULL AUTO_INCREMENT COMMENT 'Identificador único da linha consolidada',
  `data_competencia` date NOT NULL COMMENT 'Primeiro dia do mês de competência (coluna Data: AAAA-MM-01)',
  `ano` smallint NOT NULL COMMENT 'Ano civil da meta (ex: 2025, 2026)',
  `mes` tinyint NOT NULL COMMENT 'Mês numérico da meta (1 a 12)',
  `loja` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Unidade: EMPRESA (consolidado) ou LOJA 01, LOJA 02, FILIAL 01, BELA VISTA',
  `supervisor` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Gestor comercial responsável pelo bloco de setores (ALLAN, JHONNE, VICTOR/ANA, MARIO, EDNA)',
  `setor` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Setor mercadológico avaliado no relatório gerencial',
  `vendas_meta_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Meta mensal de faturamento em R$',
  `vendas_realizado_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Faturamento mensal efetivamente realizado em R$',
  `vendas_desempenho` decimal(9,6) DEFAULT '0.000000' COMMENT 'Índice de atingimento de vendas (Realizado / Meta)',
  `compras_meta_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Cota/meta mensal de compras em R$',
  `compras_realizado_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Volume financeiro de compras realizadas no mês em R$',
  `compras_desempenho` decimal(9,6) DEFAULT '0.000000' COMMENT 'Índice de execução da meta de compras (Realizado / Meta)',
  `margem_meta_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Meta de margem bruta em valor absoluto (R$)',
  `margem_meta_perc` decimal(9,6) DEFAULT '0.000000' COMMENT 'Percentual de margem bruta objetivo (Meta)',
  `margem_realizado_rs` decimal(18,2) DEFAULT '0.00' COMMENT 'Margem bruta realizada em R$ (incluindo bonificações comerciais)',
  `margem_real_perc` decimal(9,6) DEFAULT '0.000000' COMMENT 'Percentual de margem bruta efetivamente alcançado',
  `margem_desempenho` decimal(9,6) DEFAULT '0.000000' COMMENT 'Índice de atingimento da margem',
  PRIMARY KEY (`id_meta_registro`),
  UNIQUE KEY `uq_competencia_loja_setor` (`data_competencia`, `loja`, `setor`),
  KEY `idx_metas_ano_mes` (`ano`, `mes`),
  KEY `idx_metas_supervisor` (`supervisor`),
  KEY `idx_metas_loja` (`loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Espelho relacional da aba Base_Analise de Banco_Analise_Metas.xlsx';

CREATE TABLE IF NOT EXISTS `log_avisos_auditoria_pdf` (
  `id_aviso` int NOT NULL AUTO_INCREMENT COMMENT 'Identificador do alerta de reconciliação',
  `ano` smallint NOT NULL COMMENT 'Ano do PDF auditado',
  `mes` tinyint NOT NULL COMMENT 'Mês do PDF auditado',
  `tipo` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Categoria da divergência detectada pelo validador Python',
  `loja` varchar(60) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Unidade/aba envolvida',
  `setor` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Setor mercadológico envolvido',
  `detalhe` text COLLATE utf8mb4_unicode_ci COMMENT 'Explicação matemática da diferença (ex: soma das lojas vs consolidado EMPRESA)',
  PRIMARY KEY (`id_aviso`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Espelho relacional da aba Avisos gerada na validação de integridade dos PDFs';


-- ############################################################################
-- BANCO 08: analise_comercial (Espelho MySQL de banco_analise_comercial.db)
-- Finalidade : Data Mart Executivo Comercial & Operacional (integra o Star
--              Schema de Vendas/Metas e a base operacional 'Dados - Consolidado'
--              consumida no painel Analise comercial.pbix).
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `analise_comercial`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `analise_comercial`;

CREATE TABLE IF NOT EXISTS `dados_consolidado_operacional` (
  `id_registro` bigint NOT NULL AUTO_INCREMENT COMMENT 'Chave primária sequencial do registro operacional',
  `data_registro` date NOT NULL COMMENT 'Data do evento comercial/recebimento (coluna DATA no Power BI)',
  `loja` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Unidade física (coluna LOJA no Power BI)',
  `nota` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Número da NF-e auditada (coluna NOTA no Power BI)',
  `empresa_fornecedor` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Razão social / nome do fornecedor (coluna EMPRESA no Power BI)',
  `ocorrencia` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Descrição da divergência apontada (coluna OCORRENCIA)',
  `status_recebimento` varchar(80) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Status final: Recebeu / Não recebeu (coluna STATUS)',
  `comprador` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Comprador titular acionado (coluna COMPRADOR)',
  `setor_responsavel_divergencia` varchar(80) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Setor causador: Comercial, Fornecedor ou CPD',
  `recebedor` varchar(120) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Conferente responsável (coluna RECEBIMENTO)',
  `taxa_sucesso` tinyint NOT NULL DEFAULT '1' COMMENT 'Indicador de eficiência operacional (1=Sucesso, 0=Com falha impeditiva)',
  PRIMARY KEY (`id_registro`),
  KEY `idx_comercial_data_loja` (`data_registro`, `loja`),
  KEY `idx_comercial_comprador` (`comprador`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Tabela operacional consolidada consumida diretamente pelos visuais de Analise comercial.pbix';


-- ############################################################################
-- BANCO 09: price_intelligence (Espelho SQL de historico_precos.db / PesquisaPreco_v4)
-- Finalidade : Monitoramento automatizado de preços concorrenciais, matching de
--              produtos via EAN/similaridade textual e histórico de dispersão.
-- ############################################################################

CREATE DATABASE IF NOT EXISTS `price_intelligence`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE `price_intelligence`;

CREATE TABLE IF NOT EXISTS `historico_coletas_precos` (
  `id_coleta` bigint NOT NULL AUTO_INCREMENT COMMENT 'Chave primária da coleta concorrencial',
  `data_hora_coleta` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Timestamp exato do scraping/coleta',
  `meu_codigo_plu` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código PLU interno na rede',
  `meu_produto` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Descrição interna do nosso SKU',
  `meu_ean` varchar(30) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Código de barras EAN-13 de referência',
  `concorrente_loja` varchar(120) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Nome do concorrente monitorado',
  `produto_concorrente` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Título capturado no e-commerce/encarte concorrente',
  `ean_concorrente` varchar(30) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'EAN identificado no concorrente',
  `preco_normal` decimal(12,2) DEFAULT NULL COMMENT 'Preço regular praticado pelo concorrente (R$)',
  `preco_oferta` decimal(12,2) DEFAULT NULL COMMENT 'Preço promocional/clube praticado pelo concorrente (R$)',
  `similaridade_perc` decimal(5,2) DEFAULT NULL COMMENT 'Score de matching semântico/fuzzy (0 a 100%)',
  `faixa_competitividade` varchar(40) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Classificação (Mais Barato, Alinhado, Mais Caro)',
  `url_origem` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Link auditável da oferta coletada',
  PRIMARY KEY (`id_coleta`),
  KEY `idx_coleta_ean` (`meu_ean`),
  KEY `idx_coleta_data_conc` (`data_hora_coleta`, `concorrente_loja`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Histórico temporal de pesquisas de preços e posicionamento competitivo';


-- ############################################################################
-- CONSULTA EXECUTIVA INTEGRADA CROSS-DATABASE (VISÃO 360º DO ECOSSISTEMA)
-- Objetivo: Demonstrar como os bancos MySQL conversam entre si por Competência,
--           Loja e Comprador (Vendas Setoriais + Orçamento + Trocas + CPD).
-- ############################################################################

/*
SELECT
    DATE_FORMAT(fas.data, '%Y-%m')                        AS competencia,
    dl.descricao_loja                                     AS loja,
    dc.descricao_comprador                                AS comprador,
    SUM(fas.venda)                                        AS faturamento_setorial_rs,
    SUM(fas.lucro)                                        AS lucro_bruto_setorial_rs,
    ROUND(SUM(fas.lucro) / NULLIF(SUM(fas.venda), 0), 4)  AS margem_setorial_perc,
    COALESCE(trocas_mes.custo_trocas_rs, 0)               AS custo_total_trocas_rs,
    ROUND(
        COALESCE(trocas_mes.custo_trocas_rs, 0)
        / NULLIF(SUM(fas.venda), 0),
        4
    )                                                     AS indice_trocas_sobre_venda_perc
FROM `analise_setorial`.`fato_analise_setorial` fas
INNER JOIN `analise_setorial`.`dim_loja` dl
    ON dl.pk_loja = fas.fk_loja
INNER JOIN `analise_setorial`.`dim_produto` dp
    ON dp.pk_produto = fas.fk_produto
INNER JOIN `analise_setorial`.`dim_mercadologico` dm
    ON dm.pk_mercadologico = dp.fk_mercadologico
LEFT JOIN `analise_setorial`.`dim_comprador` dc
    ON dc.pk_comprador = dm.fk_comprador
LEFT JOIN (
    SELECT
        DATE_FORMAT(fm._data, '%Y-%m') AS ano_mes,
        dloj.loja                      AS nome_loja,
        dcomp.comprador                AS nome_comprador,
        SUM(fm.custo_total)            AS custo_trocas_rs
    FROM `trocas`.`fato_movimentacao` fm
    INNER JOIN `trocas`.`dim_lojas` dloj
        ON dloj.pk_loja = fm.fk_loja
    INNER JOIN `trocas`.`dim_produtos` dprod
        ON dprod.pk_produto = fm.fk_produto
    INNER JOIN `trocas`.`dim_mercadologico` dmerc
        ON dmerc.pk_mercadologico = dprod.fk_mercadologico
    INNER JOIN `trocas`.`dim_comprador` dcomp
        ON dcomp.pk_comprador = dmerc.fk_comprador
    GROUP BY DATE_FORMAT(fm._data, '%Y-%m'), dloj.loja, dcomp.comprador
) trocas_mes
    ON trocas_mes.ano_mes = DATE_FORMAT(fas.data, '%Y-%m')
   AND UPPER(trocas_mes.nome_comprador) = UPPER(dc.descricao_comprador)
GROUP BY
    DATE_FORMAT(fas.data, '%Y-%m'),
    dl.descricao_loja,
    dc.descricao_comprador,
    trocas_mes.custo_trocas_rs
ORDER BY
    competencia DESC,
    faturamento_setorial_rs DESC;
*/

SET FOREIGN_KEY_CHECKS = 1;
