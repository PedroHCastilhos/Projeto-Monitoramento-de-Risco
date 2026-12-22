/* =====================================================================
   01 - Criação do banco, tabelas, índices e procedure
   Recria a estrutura do zero.

   ATENÇÃO: apaga as tabelas existentes e todos os dados delas.
   Execute depois o 02 para gerar os dados e o 03 para as views.
   ===================================================================== */
IF DB_ID('MonitoramentoDeRisco') IS NULL
    CREATE DATABASE MonitoramentoDeRisco;
GO

USE MonitoramentoDeRisco;
GO

DROP TABLE IF EXISTS dbo.PosicaoMensal;
DROP TABLE IF EXISTS dbo.Recuperacoes;
DROP TABLE IF EXISTS dbo.Parcelas;
DROP TABLE IF EXISTS dbo.Contratos;
DROP TABLE IF EXISTS dbo.Associados;
DROP TABLE IF EXISTS dbo.Produtos;
DROP TABLE IF EXISTS dbo.Segmentos;
DROP TABLE IF EXISTS dbo.Regioes;
GO



CREATE TABLE dbo.Segmentos (
    id   INT IDENTITY(1,1) PRIMARY KEY,
    nome VARCHAR(50) NOT NULL
);

CREATE TABLE dbo.Regioes (
    id   INT IDENTITY(1,1) PRIMARY KEY,
    nome VARCHAR(50) NOT NULL
);

CREATE TABLE dbo.Produtos (
    id             INT IDENTITY(1,1) PRIMARY KEY,
    nome           VARCHAR(50) NOT NULL,
    possuiGarantia BIT NOT NULL
);

CREATE TABLE dbo.Associados (
    id             INT IDENTITY(1,1) PRIMARY KEY,
    nome           VARCHAR(100) NOT NULL,
    renda          DECIMAL(12,2) NOT NULL,
    segmentoId     INT NOT NULL
        CONSTRAINT FK_Associados_Segmentos FOREIGN KEY REFERENCES dbo.Segmentos(id),
    regiaoId       INT NOT NULL
        CONSTRAINT FK_Associados_Regioes FOREIGN KEY REFERENCES dbo.Regioes(id),
    dataNascimento DATE NOT NULL,
    canal          VARCHAR(10) NOT NULL
        CONSTRAINT CK_Associados_Canal CHECK (canal IN ('Digital', 'Agência'))
);

CREATE TABLE dbo.Contratos (
    id              INT IDENTITY(1,1) PRIMARY KEY,
    associadoId     INT NOT NULL
        CONSTRAINT FK_Contratos_Associados FOREIGN KEY REFERENCES dbo.Associados(id),
    produtoId       INT NOT NULL
        CONSTRAINT FK_Contratos_Produtos FOREIGN KEY REFERENCES dbo.Produtos(id),
    valor           DECIMAL(12,2) NOT NULL,
    prazo           INT NOT NULL CONSTRAINT CK_Contratos_Prazo CHECK (prazo > 0),
    taxaJurosMensal DECIMAL(6,4) NOT NULL,   
    dataConcessao   DATE NOT NULL
);

CREATE TABLE dbo.Parcelas (
    id            INT IDENTITY(1,1) PRIMARY KEY,
    contratoId    INT NOT NULL
        CONSTRAINT FK_Parcelas_Contratos FOREIGN KEY REFERENCES dbo.Contratos(id),
    numeroParcela INT NOT NULL,
    vencimento    DATE NOT NULL,
    valorParcela  DECIMAL(12,2) NOT NULL,
    dataPagamento DATE NULL,                 
    valorPago     DECIMAL(12,2) NULL
);

CREATE TABLE dbo.Recuperacoes (
    id              INT IDENTITY(1,1) PRIMARY KEY,
    contratoId      INT NOT NULL
        CONSTRAINT FK_Recuperacoes_Contratos FOREIGN KEY REFERENCES dbo.Contratos(id),
    dataRecuperacao DATE NOT NULL,
    valor           DECIMAL(12,2) NOT NULL
);

CREATE TABLE dbo.PosicaoMensal (
    mesReferencia DATE NOT NULL,             
    contratoId    INT NOT NULL
        CONSTRAINT FK_PosicaoMensal_Contratos FOREIGN KEY REFERENCES dbo.Contratos(id),
    saldoDevedor  DECIMAL(14,2) NOT NULL,
    diasAtraso    INT NOT NULL,
    faixaAtraso   VARCHAR(20) NOT NULL,
    ordemFaixa    TINYINT NOT NULL,          
    CONSTRAINT PK_PosicaoMensal PRIMARY KEY (mesReferencia, contratoId)
);
GO



CREATE INDEX IX_Parcelas_Contrato
    ON dbo.Parcelas (contratoId) INCLUDE (vencimento, dataPagamento, valorParcela);
CREATE INDEX IX_Contratos_Associado ON dbo.Contratos (associadoId);
CREATE INDEX IX_PosicaoMensal_Contrato ON dbo.PosicaoMensal (contratoId, mesReferencia);
GO



CREATE OR ALTER PROCEDURE dbo.sp_AtualizarPosicaoMensal
    @dataBase DATE
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.PosicaoMensal;

    DECLARE @inicio DATE = (SELECT EOMONTH(MIN(dataConcessao)) FROM dbo.Contratos);
    IF @inicio IS NULL RETURN;

    WITH Meses AS (
        SELECT EOMONTH(@inicio, x.n - 1) AS mesRef
        FROM (SELECT TOP (600) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS n
              FROM sys.all_objects) x
        WHERE EOMONTH(@inicio, x.n - 1) <= @dataBase
    ),
    Base AS (
        SELECT
            m.mesRef,
            p.contratoId,
            SUM(CASE WHEN p.dataPagamento IS NULL OR p.dataPagamento > m.mesRef
                     THEN 1 ELSE 0 END) AS parcelasAbertas,
            MIN(CASE WHEN p.vencimento <= m.mesRef
                      AND (p.dataPagamento IS NULL OR p.dataPagamento > m.mesRef)
                     THEN p.vencimento END) AS vencimentoMaisAntigo,
            SUM(CASE WHEN p.dataPagamento IS NULL OR p.dataPagamento > m.mesRef
                     THEN p.valorParcela
                          / POWER(CAST(1 + c.taxaJurosMensal AS FLOAT),
                                  CASE WHEN p.vencimento > m.mesRef
                                       THEN DATEDIFF(MONTH, m.mesRef, p.vencimento) ELSE 0 END)
                     ELSE 0 END) AS saldo
        FROM Meses m
        JOIN dbo.Contratos c ON c.dataConcessao <= m.mesRef
        JOIN dbo.Parcelas p ON p.contratoId = c.id
        GROUP BY m.mesRef, p.contratoId
    )
    INSERT INTO dbo.PosicaoMensal
        (mesReferencia, contratoId, saldoDevedor, diasAtraso, faixaAtraso, ordemFaixa)
    SELECT
        b.mesRef,
        b.contratoId,
        CAST(b.saldo AS DECIMAL(14,2)),
        d.dias,
        f.faixa,
        f.ordem
    FROM Base b
    CROSS APPLY (SELECT ISNULL(DATEDIFF(DAY, b.vencimentoMaisAntigo, b.mesRef), 0) AS dias) d
    CROSS APPLY (SELECT
        CASE WHEN d.dias = 0    THEN 'Em dia'
             WHEN d.dias <= 30  THEN '1 a 30 dias'
             WHEN d.dias <= 60  THEN '31 a 60 dias'
             WHEN d.dias <= 90  THEN '61 a 90 dias'
             WHEN d.dias <= 180 THEN '91 a 180 dias'
             WHEN d.dias <= 360 THEN '181 a 360 dias'
             ELSE 'Acima de 360 dias' END AS faixa,
        CASE WHEN d.dias = 0    THEN 1
             WHEN d.dias <= 30  THEN 2
             WHEN d.dias <= 60  THEN 3
             WHEN d.dias <= 90  THEN 4
             WHEN d.dias <= 180 THEN 5
             WHEN d.dias <= 360 THEN 6
             ELSE 7 END AS ordem) f
    WHERE b.parcelasAbertas > 0;
END;
GO