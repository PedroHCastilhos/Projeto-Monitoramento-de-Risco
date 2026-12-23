/* =====================================================================
   03 - Views para o Power BI
   O Power BI lê estas views, não as tabelas. Assim as regras de
   negócio ficam no banco, versionadas no GitHub.
   Execute depois do 01 e do 02.
   ===================================================================== */
USE MonitoramentoDeRisco;
GO

/* Dimensão de associados ------------------------------------------------ */
CREATE OR ALTER VIEW dbo.vw_Associados AS
SELECT
    a.id AS associadoId,
    a.nome,
    a.renda,
    CASE WHEN a.renda < 2000  THEN '1. Até R$ 2 mil'
         WHEN a.renda < 5000  THEN '2. R$ 2 a 5 mil'
         WHEN a.renda < 10000 THEN '3. R$ 5 a 10 mil'
         ELSE '4. Acima de R$ 10 mil' END AS faixaRenda,
    i.idade,
    CASE WHEN i.idade < 25 THEN '1. Até 24 anos'
         WHEN i.idade < 40 THEN '2. 25 a 39 anos'
         WHEN i.idade < 60 THEN '3. 40 a 59 anos'
         ELSE '4. 60 anos ou mais' END AS faixaEtaria,
    s.nome AS segmento,
    r.nome AS regiao,
    a.canal
FROM dbo.Associados a
JOIN dbo.Segmentos s ON s.id = a.segmentoId
JOIN dbo.Regioes r   ON r.id = a.regiaoId
CROSS JOIN (SELECT MAX(mesReferencia) AS dataRef FROM dbo.PosicaoMensal) b
CROSS APPLY (SELECT DATEDIFF(DAY, a.dataNascimento, b.dataRef) / 365 AS idade) i;
GO

/* Dimensão de contratos -------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_Contratos AS
SELECT
    c.id AS contratoId,
    c.associadoId,
    p.nome AS produto,
    CASE WHEN p.possuiGarantia = 1 THEN 'Com garantia' ELSE 'Sem garantia' END AS garantia,
    c.valor AS valorConcedido,
    c.prazo,
    c.taxaJurosMensal,
    c.dataConcessao,
    DATEFROMPARTS(YEAR(c.dataConcessao), MONTH(c.dataConcessao), 1) AS safra
FROM dbo.Contratos c
JOIN dbo.Produtos p ON p.id = c.produtoId;
GO

/* Fato principal: posição mensal com perda esperada -----------------------
   Perda esperada = EAD x PD x LGD
   - EAD: saldo devedor do contrato no mês
   - PD e LGD: parâmetros ILUSTRATIVOS, definidos só para o projeto
     (PD pela faixa de atraso; LGD pela existência de garantia).        */
CREATE OR ALTER VIEW dbo.vw_PosicaoMensal AS
SELECT
    pm.mesReferencia,
    pm.contratoId,
    pm.saldoDevedor,
    pm.diasAtraso,
    pm.faixaAtraso,
    pm.ordemFaixa,
    CASE WHEN pm.diasAtraso > 90 THEN 1 ELSE 0 END AS inadimplente90,
    k.pd,
    k.lgd,
    CAST(pm.saldoDevedor * k.pd * k.lgd AS DECIMAL(14,2)) AS perdaEsperada
FROM dbo.PosicaoMensal pm
JOIN dbo.Contratos c ON c.id = pm.contratoId
JOIN dbo.Produtos p  ON p.id = c.produtoId
CROSS APPLY (SELECT
    CAST(CASE pm.ordemFaixa WHEN 1 THEN 0.02    -- em dia
                            WHEN 2 THEN 0.12    -- 1 a 30 dias
                            WHEN 3 THEN 0.35    -- 31 a 60 dias
                            WHEN 4 THEN 0.60    -- 61 a 90 dias
                            ELSE 1.00 END       -- acima de 90 dias: default
         AS DECIMAL(5,4)) AS pd,
    CAST(CASE WHEN p.possuiGarantia = 1 THEN 0.35 ELSE 0.75 END AS DECIMAL(5,4)) AS lgd) k;
GO

/* Safras: % de contratos que chegaram a 90+ dias de atraso até cada mês
   de vida (MOB = meses desde a concessão). Curva usada para comparar se
   as concessões recentes estão melhores ou piores que as antigas.     */
CREATE OR ALTER VIEW dbo.vw_Safras AS
WITH Primeira90 AS (
    SELECT contratoId, MIN(mesReferencia) AS mes90
    FROM dbo.PosicaoMensal
    WHERE diasAtraso > 90
    GROUP BY contratoId
),
Base AS (
    SELECT
        c.id,
        DATEFROMPARTS(YEAR(c.dataConcessao), MONTH(c.dataConcessao), 1) AS safra,
        c.valor,
        f.mes90
    FROM dbo.Contratos c
    LEFT JOIN Primeira90 f ON f.contratoId = c.id
),
Mob AS (
    SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS mob
    FROM sys.all_objects
)
SELECT
    b.safra,
    m.mob,
    COUNT(*) AS contratos,
    SUM(b.valor) AS valorConcedido,
    SUM(CASE WHEN b.mes90 <= EOMONTH(b.safra, m.mob) THEN 1 ELSE 0 END) AS contratosEver90,
    SUM(CASE WHEN b.mes90 <= EOMONTH(b.safra, m.mob) THEN b.valor ELSE 0 END) AS valorEver90
FROM Base b
CROSS JOIN Mob m
CROSS JOIN (SELECT MAX(mesReferencia) AS dataRef FROM dbo.PosicaoMensal) d
WHERE EOMONTH(b.safra, m.mob) <= d.dataRef      -- só meses que já aconteceram
GROUP BY b.safra, m.mob;
GO

/* Migração de risco: de qual faixa para qual faixa cada contrato foi
   de um mês para o seguinte. Vira uma matriz no Power BI.            */
CREATE OR ALTER VIEW dbo.vw_MigracaoRisco AS
SELECT
    a.mesReferencia AS mesOrigem,
    a.faixaAtraso   AS faixaOrigem,
    a.ordemFaixa    AS ordemOrigem,
    ISNULL(b.faixaAtraso, 'Liquidado') AS faixaDestino,
    ISNULL(b.ordemFaixa, 8)            AS ordemDestino,
    COUNT(*)            AS contratos,
    SUM(a.saldoDevedor) AS saldoOrigem
FROM dbo.PosicaoMensal a
LEFT JOIN dbo.PosicaoMensal b
       ON b.contratoId = a.contratoId
      AND b.mesReferencia = EOMONTH(a.mesReferencia, 1)
WHERE a.mesReferencia < (SELECT MAX(mesReferencia) FROM dbo.PosicaoMensal)
GROUP BY a.mesReferencia, a.faixaAtraso, a.ordemFaixa,
         ISNULL(b.faixaAtraso, 'Liquidado'), ISNULL(b.ordemFaixa, 8);
GO

/* Recuperações por contrato --------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_Recuperacoes AS
SELECT contratoId, dataRecuperacao, valor AS valorRecuperado
FROM dbo.Recuperacoes;
GO