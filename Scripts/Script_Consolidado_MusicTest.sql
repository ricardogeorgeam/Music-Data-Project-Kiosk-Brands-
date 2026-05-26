-- =========================================================================
-- PIPELINE DE EXECUÇÃO ETL - PROJETO MUSICTEST
-- Objetivo: Ingestão de dados, Limpeza Automatizada e Carga do Star Schema
-- =========================================================================

USE MusicTest;
GO

-- =========================================================================
-- ETAPA 1: INGESTÃO E CONFIGURAÇÃO DA TABELA BRUTA (STAGING)
-- =========================================================================
PRINT 'Iniciando Etapa 1: Ingestão de Dados Brutos...';

-- 1. Criação da Tabela de Estágio (Rascunho temporário)
IF OBJECT_ID('dbo.staging_musicas', 'U') IS NOT NULL 
    DROP TABLE dbo.staging_musicas;
GO

CREATE TABLE dbo.staging_musicas (
    id                VARCHAR(255),
    titulo            VARCHAR(500),
    artista           VARCHAR(500),
    genero            VARCHAR(255),
    ano               VARCHAR(50),
    streams           VARCHAR(50),
    energia           VARCHAR(50),
    dancabilidade     VARCHAR(50),
    volume_db         VARCHAR(50),
    vivacidade        VARCHAR(50),
    valencia          VARCHAR(50),
    duracao_segundos  VARCHAR(50),
    acustica          VARCHAR(50),
    fala              VARCHAR(50),
    popularidade      VARCHAR(100)
);
GO

-- 2. Importação blindada via BULK INSERT
BULK INSERT dbo.staging_musicas
FROM 'C:\Users\ricardo.moura\Downloads\Music Test.csv'
WITH (
    FORMAT          = 'CSV',       
    FIRSTROW        = 2,           
    FIELDTERMINATOR = ',',         
    ROWTERMINATOR   = '0x0a',      -- Evita o erro 7301
    CODEPAGE        = '65001'      -- Mantém a acentuação em UTF-8
);
GO

-- 3. Criação da Tabela Bruta Oficial (Com o ID automático no começo!)
IF OBJECT_ID('dbo.musicas', 'U') IS NOT NULL 
    DROP TABLE dbo.musicas;
GO

CREATE TABLE dbo.musicas (
    id                INT IDENTITY(1,1) PRIMARY KEY, -- ID perfeito na primeira posição
    titulo            VARCHAR(500),
    artista           VARCHAR(500),
    genero            VARCHAR(255),
    ano               VARCHAR(50),
    streams           VARCHAR(50),
    energia           VARCHAR(50),
    dancabilidade     VARCHAR(50),
    volume_db         VARCHAR(50),
    vivacidade        VARCHAR(50),
    valencia          VARCHAR(50),
    duracao_segundos  VARCHAR(50),
    acustica          VARCHAR(50),
    fala              VARCHAR(50),
    popularidade      VARCHAR(100)
);
GO

-- 4. Transferência de dados aplicando o primeiro tratamento na popularidade
INSERT INTO dbo.musicas (
    titulo, artista, genero, ano, streams, energia, dancabilidade, 
    volume_db, vivacidade, valencia, duracao_segundos, acustica, fala, popularidade
)
SELECT 
    titulo, 
    artista, 
    genero, 
    ano, 
    streams, 
    energia, 
    dancabilidade, 
    volume_db, 
    vivacidade, 
    valencia, 
    duracao_segundos, 
    acustica, 
    fala, 
    TRIM(REPLACE(REPLACE(popularidade, ';', ''), CHAR(13), ''))
FROM dbo.staging_musicas;
GO

-- 5. Elimina a tabela de staging para manter o banco limpo
DROP TABLE dbo.staging_musicas;
GO


-- =========================================================================
-- ETAPA 1.1: LIMPEZA AUTOMÁTICA DE ASPAS DE TODAS AS COLUNAS
-- =========================================================================

UPDATE dbo.musicas
SET titulo           = REPLACE(titulo, '"', ''),
    artista          = REPLACE(artista, '"', ''),
    genero           = REPLACE(genero, '"', ''),
    ano              = REPLACE(ano, '"', ''),
    streams          = REPLACE(streams, '"', ''),
    energia          = REPLACE(energia, '"', ''),
    dancabilidade    = REPLACE(dancabilidade, '"', ''),
    volume_db        = REPLACE(volume_db, '"', ''),
    vivacidade       = REPLACE(vivacidade, '"', ''),
    valencia         = REPLACE(valencia, '"', ''),
    duracao_segundos = REPLACE(duracao_segundos, '"', ''),
    acustica         = REPLACE(acustica, '"', ''),
    fala             = REPLACE(fala, '"', ''),
    popularidade     = REPLACE(popularidade, '"', '');
GO


-- =========================================================================
-- ETAPA 2: CRIAÇÃO E CARGA DO MODELO DIMENSIONAL (STAR SCHEMA)
-- =========================================================================

-- 1. Remoção segura das tabelas anteriores (Fato primeiro devido às chaves estrangeiras)
IF OBJECT_ID('dbo.fato_musicas', 'U') IS NOT NULL DROP TABLE dbo.fato_musicas;
IF OBJECT_ID('dbo.dim_artistas', 'U') IS NOT NULL DROP TABLE dbo.dim_artistas;
IF OBJECT_ID('dbo.dim_generos', 'U') IS NOT NULL DROP TABLE dbo.dim_generos;
GO

-- 2. Criação da estrutura das Dimensões
CREATE TABLE dbo.dim_artistas (
    id_artista   INT IDENTITY(1,1) PRIMARY KEY,
    nome_artista VARCHAR(500) NOT NULL
);
GO

CREATE TABLE dbo.dim_generos (
    id_genero   INT IDENTITY(1,1) PRIMARY KEY,
    nome_genero VARCHAR(255) NOT NULL
);
GO

-- 3. Carga de dados únicos e limpos nas Dimensões
INSERT INTO dbo.dim_artistas (nome_artista)
SELECT DISTINCT artista 
FROM dbo.musicas
WHERE artista IS NOT NULL AND artista <> '';
GO

INSERT INTO dbo.dim_generos (nome_genero)
SELECT DISTINCT genero 
FROM dbo.musicas
WHERE genero IS NOT NULL AND genero <> '';
GO


-- =========================================================================
-- ETAPA 3: CRIAÇÃO E CARGA DA TABELA FATO
-- =========================================================================

-- 1. Criação da Tabela Fato com chaves estrangeiras amarradas
CREATE TABLE dbo.fato_musicas (
    id_musica         INT PRIMARY KEY,          -- Relaciona diretamente com o ID da tabela bruta
    titulo            VARCHAR(500),
    id_artista        INT,                      -- FK para a Dim Artistas
    id_genero         INT,                      -- FK para a Dim Gêneros
    ano               INT,
    streams           BIGINT,
    energia           INT,
    dancabilidade     INT,
    volume_db         DECIMAL(5,2),
    duracao_segundos  INT,
    popularidade      INT,
    FOREIGN KEY (id_artista) REFERENCES dbo.dim_artistas(id_artista),
    FOREIGN KEY (id_genero)  REFERENCES dbo.dim_generos(id_genero)
);
GO

-- 2. Carga com o mapeamento de IDs (DE/PARA) e conversões numéricas seguras
INSERT INTO dbo.fato_musicas
SELECT 
    m.id,
    m.titulo,
    a.id_artista,
    g.id_genero,
    TRY_CAST(m.ano AS INT),
    TRY_CAST(m.streams AS BIGINT),
    TRY_CAST(m.energia AS INT),
    TRY_CAST(m.dancabilidade AS INT),
    TRY_CAST(m.volume_db AS DECIMAL(5,2)),
    TRY_CAST(m.duracao_segundos AS INT),
    TRY_CAST(m.popularidade AS INT)
FROM dbo.musicas m
LEFT JOIN dbo.dim_artistas a ON m.artista = a.nome_artista
LEFT JOIN dbo.dim_generos  g ON m.genero = g.nome_genero;
GO


-- =========================================================================
-- ETAPA 4: VALIDAÇÃO DO PROJETO
-- =========================================================================

SELECT TOP 10 
    f.id_musica,
    f.titulo,
    a.nome_artista,
    g.nome_genero,
    f.ano,
    f.streams,
    f.popularidade
FROM dbo.fato_musicas f
INNER JOIN dbo.dim_artistas a ON f.id_artista = a.id_artista
INNER JOIN dbo.dim_generos  g ON f.id_genero = g.id_genero;
GO

-- =========================================================================
-- ETAPA 5: MÉTRICAS DE STREAMS POR GÊNERO
-- =========================================================================

SELECT 
    g.nome_genero AS GENERO,

    SUM(M.STREAMS) AS TOTAL_STREAMS, -- total de streams por gênero para entender a popularidade geral de cada estilo musical

    CAST(AVG(M.STREAMS * 1.0) AS DECIMAL(18,2)) AS MEDIA_STREAMS, --Média de streams com base no genero

   CAST(STDEV(M.STREAMS) AS DECIMAL(18,2)) AS DESVIO_PADRAO -- Desvio padrão para entender a dispersão dos streams por gênero e validar a média para evitar erros
FROM 
    dbo.fato_musicas M
INNER JOIN dbo.dim_generos G ON M.id_genero = G.id_genero
GROUP BY 
    g.nome_genero
ORDER BY 
    TOTAL_STREAMS DESC;
GO
-- =========================================================================
-- ETAPA 6: TOTAL DE STREAMINGS POR ARTISTA EM CADA ANO 
-- =========================================================================

SELECT 
    A.nome_artista AS ARTISTA,
    M.ANO AS ANO,
    SUM(M.STREAMS) AS TOTAL_STREAMS 
FROM 
    dbo.fato_musicas M
INNER JOIN dbo.dim_artistas A ON M.id_artista = A.id_artista
WHERE 
    M.ANO IS NOT NULL -- FILTRO: Remove as linhas em branco de ANO para minimizar redundancias 
GROUP BY
    A.nome_artista,
    M.ANO
ORDER BY 
    ANO DESC,           --Agrupamento por ano e dentro de cada ano, ordenação por total de streams para destacar os artistas mais ouvidos em cada período
    TOTAL_STREAMS DESC;
GO
    
-- =========================================================================
-- ETAPA 7: CONSULTA DE DADOS ANONIMIZADOS
-- Requisito: Exibir a tabela completa mascarando artista e gênero por IDs
-- =========================================================================

USE MusicTest;
GO

SELECT 
    id_musica,
    titulo,
    id_artista, -- Nome do artista mascarado pelo ID numérico
    id_genero,  -- Gênero mascarado pelo ID numérico
    ano,
    streams,
    energia,
    dancabilidade,
    volume_db,
    duracao_segundos,
    popularidade
FROM 
    dbo.fato_musicas;
GO