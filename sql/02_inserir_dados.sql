/* =====================================================================
   02 - Inserção de dados fictícios
   Cria uma carteira simulada de crédito: associados, contratos,
   parcelas (com atrasos e inadimplência), recuperações e a posição
   mensal. Todos os dados são aleatórios e fictícios.

   Execute depois do 01. ATENÇÃO: apaga todos os dados atuais das
   tabelas antes de gerar.
   Cada execução gera uma carteira diferente. Leva cerca de 1 minuto.
   ===================================================================== */
USE MonitoramentoDeRisco;
GO
SET NOCOUNT ON;

DECLARE @dataBase      DATE = '2026-11-30';  
DECLARE @inicio        DATE = '2023-01-01';  
DECLARE @qtdAssociados INT  = 5000;

DELETE FROM dbo.PosicaoMensal;
DELETE FROM dbo.Recuperacoes;
DELETE FROM dbo.Parcelas;
DELETE FROM dbo.Contratos;
DELETE FROM dbo.Associados;
DELETE FROM dbo.Produtos;
DELETE FROM dbo.Segmentos;
DELETE FROM dbo.Regioes;



INSERT INTO dbo.Segmentos (nome) VALUES
    ('Assalariado'), ('Servidor Público'), ('Aposentado/Pensionista'),
    ('Autônomo'), ('Produtor Rural');

INSERT INTO dbo.Regioes (nome) VALUES
    ('Porto Alegre e Região Metropolitana'), ('Serra Gaúcha'),
    ('Vale do Taquari'), ('Região Central'), ('Fronteira Oeste');

INSERT INTO dbo.Produtos (nome, possuiGarantia) VALUES
    ('Crédito Pessoal', 0), ('Consignado', 0), ('Financiamento de Veículo', 1),
    ('Crédito Rural', 1), ('Crédito Imobiliário', 1);

DROP TABLE IF EXISTS #Numeros;
SELECT TOP (20000) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS n
INTO #Numeros
FROM sys.all_objects a CROSS JOIN sys.all_objects b;

DECLARE @nomes TABLE (i INT IDENTITY(1,1), nome VARCHAR(30));
INSERT INTO @nomes (nome) VALUES
    ('Ana'), ('Bruno'), ('Camila'), ('Daniel'), ('Eduarda'), ('Felipe'),
    ('Gabriela'), ('Gustavo'), ('Helena'), ('Igor'), ('Juliana'), ('Lucas'),
    ('Larissa'), ('Mateus'), ('Mariana'), ('Nicolas'), ('Natália'), ('Otávio'),
    ('Patrícia'), ('Rafael'), ('Renata'), ('Rodrigo'), ('Sofia'), ('Thiago'),
    ('Vanessa'), ('Vinícius'), ('Beatriz'), ('Leonardo'), ('Carolina'), ('Marcelo');

DECLARE @sobrenomes TABLE (i INT IDENTITY(1,1), nome VARCHAR(30));
INSERT INTO @sobrenomes (nome) VALUES
    ('Silva'), ('Santos'), ('Oliveira'), ('Souza'), ('Pereira'), ('Costa'),
    ('Rodrigues'), ('Almeida'), ('Nascimento'), ('Lima'), ('Araújo'), ('Fernandes'),
    ('Carvalho'), ('Gomes'), ('Martins'), ('Rocha'), ('Ribeiro'), ('Alves'),
    ('Monteiro'), ('Mendes'), ('Barros'), ('Freitas'), ('Barbosa'), ('Pinto'),
    ('Moura'), ('Cavalcanti'), ('Dias'), ('Castro'), ('Campos'), ('Cardoso');

DROP TABLE IF EXISTS #A;
SELECT
    n AS aid,
    RAND(CHECKSUM(NEWID())) AS uSeg,
    RAND(CHECKSUM(NEWID())) AS uReg,
    RAND(CHECKSUM(NEWID())) AS uRenda,
    RAND(CHECKSUM(NEWID())) AS uIdade,
    RAND(CHECKSUM(NEWID())) AS uCanal,
    ABS(CHECKSUM(NEWID()) % 30) + 1 AS iNome,
    ABS(CHECKSUM(NEWID()) % 30) + 1 AS iSob1,
    ABS(CHECKSUM(NEWID()) % 30) + 1 AS iSob2
INTO #A
FROM #Numeros
WHERE n <= @qtdAssociados;

DROP TABLE IF EXISTS #A2;
SELECT a.*, s.segNome, r.regNome, i.idade
INTO #A2
FROM #A a
CROSS APPLY (SELECT CASE
    WHEN a.uSeg < 0.40 THEN 'Assalariado'
    WHEN a.uSeg < 0.55 THEN 'Servidor Público'
    WHEN a.uSeg < 0.70 THEN 'Aposentado/Pensionista'
    WHEN a.uSeg < 0.90 THEN 'Autônomo'
    ELSE 'Produtor Rural' END AS segNome) s
CROSS APPLY (SELECT CASE
    WHEN a.uReg < 0.40 THEN 'Porto Alegre e Região Metropolitana'
    WHEN a.uReg < 0.60 THEN 'Serra Gaúcha'
    WHEN a.uReg < 0.72 THEN 'Vale do Taquari'
    WHEN a.uReg < 0.87 THEN 'Região Central'
    ELSE 'Fronteira Oeste' END AS regNome) r
CROSS APPLY (SELECT CASE
    WHEN s.segNome = 'Aposentado/Pensionista' THEN 58 + a.uIdade * 27  
    WHEN s.segNome = 'Produtor Rural'         THEN 25 + a.uIdade * 45   
    ELSE 18 + a.uIdade * 47 END AS idade) i;                             

INSERT INTO dbo.Associados (nome, renda, segmentoId, regiaoId, dataNascimento, canal)
SELECT
    CONCAT(nm.nome, ' ', s1.nome, ' ', s2.nome),
    ROUND(base.renda * (0.4 + 2.6 * POWER(a.uRenda, 2)), 2),  
    seg.id,
    reg.id,
    DATEADD(DAY, -CAST(a.idade * 365.25 AS INT), @dataBase),
    CASE WHEN a.uCanal < CASE WHEN a.idade < 35 THEN 0.65
                              WHEN a.idade < 55 THEN 0.40
                              ELSE 0.15 END
         THEN 'Digital' ELSE 'Agência' END                   
FROM #A2 a
JOIN @nomes nm      ON nm.i = a.iNome
JOIN @sobrenomes s1 ON s1.i = a.iSob1
JOIN @sobrenomes s2 ON s2.i = a.iSob2
JOIN dbo.Segmentos seg ON seg.nome = a.segNome
JOIN dbo.Regioes reg   ON reg.nome = a.regNome
CROSS APPLY (SELECT CASE a.segNome
    WHEN 'Assalariado'            THEN 3500
    WHEN 'Servidor Público'       THEN 7000
    WHEN 'Aposentado/Pensionista' THEN 3200
    WHEN 'Autônomo'               THEN 4500
    ELSE 8000 END AS renda) base;


DROP TABLE IF EXISTS #Q;
SELECT id AS associadoId, RAND(CHECKSUM(NEWID())) AS u
INTO #Q
FROM dbo.Associados;

DROP TABLE IF EXISTS #C0;
SELECT
    ROW_NUMBER() OVER (ORDER BY a.id, x.n) AS cid,
    a.id AS associadoId,
    s.nome AS segNome,
    a.canal,
    a.renda,
    DATEDIFF(DAY, a.dataNascimento, @dataBase) / 365.25 AS idade,
    RAND(CHECKSUM(NEWID())) AS uProd,
    RAND(CHECKSUM(NEWID())) AS uValor,
    RAND(CHECKSUM(NEWID())) AS uPrazo,
    RAND(CHECKSUM(NEWID())) AS uTaxa,
    RAND(CHECKSUM(NEWID())) AS uData,
    RAND(CHECKSUM(NEWID())) AS uDefault,
    RAND(CHECKSUM(NEWID())) AS uMomento,
    RAND(CHECKSUM(NEWID())) AS uCura,
    RAND(CHECKSUM(NEWID())) AS uRec1,
    RAND(CHECKSUM(NEWID())) AS uRec2
INTO #C0
FROM dbo.Associados a
JOIN dbo.Segmentos s ON s.id = a.segmentoId
JOIN #Q q ON q.associadoId = a.id
JOIN #Numeros x ON x.n <= CASE WHEN q.u < 0.55 THEN 1 WHEN q.u < 0.85 THEN 2 ELSE 3 END;

DROP TABLE IF EXISTS #C;
SELECT
    c.cid, c.associadoId, c.uCura, c.uRec1, c.uRec2,
    pr.id AS produtoId, pr.possuiGarantia,
    d.dataConcessao, pz.prazo, v.valor, t.taxa, pmt.parcela, risco.pd,
    df.parcelaDefault,
    cu.curado,
    CASE WHEN cu.curado = 1
         THEN DATEADD(DAY, 40 + CAST(c.uCura / 0.25 * 80 AS INT),
                      DATEADD(MONTH, df.parcelaDefault, d.dataConcessao))
    END AS dataCura
INTO #C
FROM #C0 c
CROSS APPLY (SELECT CASE
    WHEN c.segNome = 'Produtor Rural' THEN
        CASE WHEN c.uProd < 0.60 THEN 'Crédito Rural'
             WHEN c.uProd < 0.75 THEN 'Financiamento de Veículo'
             WHEN c.uProd < 0.95 THEN 'Crédito Pessoal'
             ELSE 'Crédito Imobiliário' END
    WHEN c.segNome IN ('Servidor Público', 'Aposentado/Pensionista') THEN
        CASE WHEN c.uProd < 0.55 THEN 'Consignado'
             WHEN c.uProd < 0.80 THEN 'Crédito Pessoal'
             WHEN c.uProd < 0.92 THEN 'Financiamento de Veículo'
             ELSE 'Crédito Imobiliário' END
    WHEN c.segNome = 'Assalariado' THEN
        CASE WHEN c.uProd < 0.50 THEN 'Crédito Pessoal'
             WHEN c.uProd < 0.62 THEN 'Consignado'
             WHEN c.uProd < 0.94 THEN 'Financiamento de Veículo'
             ELSE 'Crédito Imobiliário' END
    ELSE
        CASE WHEN c.uProd < 0.65 THEN 'Crédito Pessoal'
             WHEN c.uProd < 0.95 THEN 'Financiamento de Veículo'
             ELSE 'Crédito Imobiliário' END
    END AS produto) p
JOIN dbo.Produtos pr ON pr.nome = p.produto
CROSS APPLY (SELECT DATEADD(DAY, CAST(SQRT(c.uData) * DATEDIFF(DAY, @inicio, @dataBase) AS INT),
                            @inicio) AS dataConcessao) d
CROSS APPLY (SELECT CAST(CASE p.produto
    WHEN 'Crédito Pessoal'          THEN 6   + FLOOR(c.uPrazo * 31)       
    WHEN 'Consignado'               THEN 24  + FLOOR(c.uPrazo * 61)       
    WHEN 'Financiamento de Veículo' THEN 24  + FLOOR(c.uPrazo * 37)       
    WHEN 'Crédito Rural'            THEN 12  + FLOOR(c.uPrazo * 37)       
    ELSE                                 120 + 12 * FLOOR(c.uPrazo * 11)  
    END AS INT) AS prazo) pz
CROSS APPLY (SELECT ROUND(CASE p.produto
    WHEN 'Crédito Pessoal'          THEN 1000   + c.uValor * c.renda * 5
    WHEN 'Consignado'               THEN 3000   + c.uValor * c.renda * 10
    WHEN 'Financiamento de Veículo' THEN 20000  + c.uValor * 100000
    WHEN 'Crédito Rural'            THEN 20000  + c.uValor * 230000
    ELSE                                 120000 + c.uValor * 380000
    END, -2) AS valor) v
CROSS APPLY (SELECT CAST(CASE p.produto                                   
    WHEN 'Crédito Pessoal'          THEN 0.028 + c.uTaxa * 0.027
    WHEN 'Consignado'               THEN 0.015 + c.uTaxa * 0.006
    WHEN 'Financiamento de Veículo' THEN 0.014 + c.uTaxa * 0.010
    WHEN 'Crédito Rural'            THEN 0.006 + c.uTaxa * 0.005
    ELSE                                 0.008 + c.uTaxa * 0.003
    END AS DECIMAL(6,4)) AS taxa) t
CROSS APPLY (SELECT ROUND(v.valor * t.taxa
                          / (1 - POWER(CAST(1 + t.taxa AS FLOAT), -pz.prazo)), 2) AS parcela) pmt
CROSS APPLY (SELECT
      CASE p.produto WHEN 'Crédito Pessoal' THEN 0.14 WHEN 'Consignado' THEN 0.03
                     WHEN 'Financiamento de Veículo' THEN 0.07 WHEN 'Crédito Rural' THEN 0.05
                     ELSE 0.02 END
    * CASE c.segNome WHEN 'Autônomo' THEN 1.5 WHEN 'Produtor Rural' THEN 1.1
                     WHEN 'Servidor Público' THEN 0.6 WHEN 'Aposentado/Pensionista' THEN 0.7
                     ELSE 1.0 END
    * CASE WHEN c.canal = 'Digital' THEN 1.25 ELSE 1.0 END
    * CASE WHEN c.idade < 25 THEN 1.4 ELSE 1.0 END
    * CASE WHEN pmt.parcela / c.renda > 0.35 THEN 1.6               
           WHEN pmt.parcela / c.renda > 0.20 THEN 1.2 ELSE 1.0 END
    * CASE WHEN d.dataConcessao BETWEEN '2025-01-01' AND '2025-06-30'
           THEN 1.6 ELSE 1.0 END                                     
    AS pdBruta) rb
CROSS APPLY (SELECT CASE WHEN rb.pdBruta > 0.60 THEN 0.60 ELSE rb.pdBruta END AS pd) risco
CROSS APPLY (SELECT CASE WHEN c.uDefault < risco.pd
    THEN 2 + CAST(FLOOR(POWER(c.uMomento, 2) * (pz.prazo - 1)) AS INT) END AS parcelaDefault) df
CROSS APPLY (SELECT CASE WHEN df.parcelaDefault IS NOT NULL AND c.uCura < 0.25
                         THEN 1 ELSE 0 END AS curado) cu;

DROP TABLE IF EXISTS #Map;
CREATE TABLE #Map (contratoId INT PRIMARY KEY, cid BIGINT NOT NULL);

MERGE INTO dbo.Contratos AS t
USING #C AS s ON 1 = 0
WHEN NOT MATCHED THEN
    INSERT (associadoId, produtoId, valor, prazo, taxaJurosMensal, dataConcessao)
    VALUES (s.associadoId, s.produtoId, s.valor, s.prazo, s.taxa, s.dataConcessao)
OUTPUT inserted.id, s.cid INTO #Map (contratoId, cid);

DROP TABLE IF EXISTS #P;
SELECT
    m.contratoId,
    x.n AS numeroParcela,
    DATEADD(MONTH, x.n, c.dataConcessao) AS vencimento,
    c.parcela, c.pd, c.parcelaDefault, c.curado, c.dataCura,
    RAND(CHECKSUM(NEWID())) AS uAtraso
INTO #P
FROM #C c
JOIN #Map m ON m.cid = c.cid
JOIN #Numeros x ON x.n <= c.prazo;

DROP TABLE IF EXISTS #P2;
SELECT p.*, pg.dataPrevista
INTO #P2
FROM #P p
CROSS APPLY (SELECT CASE WHEN 0.06 + p.pd > 0.5 THEN 0.5 ELSE 0.06 + p.pd END AS pAtraso) l
CROSS APPLY (SELECT CASE
    WHEN p.parcelaDefault IS NOT NULL AND p.curado = 0
         AND p.numeroParcela >= p.parcelaDefault THEN NULL
    WHEN p.curado = 1
         AND p.numeroParcela BETWEEN p.parcelaDefault AND p.parcelaDefault + 2 THEN
         CASE WHEN p.dataCura > p.vencimento THEN p.dataCura ELSE p.vencimento END
    ELSE DATEADD(DAY,
         CASE WHEN p.uAtraso < l.pAtraso
              THEN 1 + CAST(POWER(p.uAtraso / l.pAtraso, 3) * 75 AS INT)
              ELSE -CAST((p.uAtraso - l.pAtraso) / (1 - l.pAtraso) * 5 AS INT) END,
         p.vencimento)
    END AS dataPrevista) pg;

INSERT INTO dbo.Parcelas
    (contratoId, numeroParcela, vencimento, valorParcela, dataPagamento, valorPago)
SELECT
    contratoId,
    numeroParcela,
    vencimento,
    parcela,
    CASE WHEN dataPrevista <= @dataBase THEN dataPrevista END,
    CASE WHEN dataPrevista <= @dataBase THEN
         ROUND(parcela * CASE WHEN dataPrevista > vencimento                -- multa 2% + juros de mora
                              THEN 1.02 + 0.00033 * DATEDIFF(DAY, vencimento, dataPrevista)
                              ELSE 1 END, 2)
    END
FROM #P2;

INSERT INTO dbo.Recuperacoes (contratoId, dataRecuperacao, valor)
SELECT m.contratoId, r.dataRec, ROUND(r.saldoDefault * r.taxaRec, 2)
FROM #C c
JOIN #Map m ON m.cid = c.cid
CROSS APPLY (SELECT
    DATEADD(DAY, 120 + CAST(c.uRec1 * 300 AS INT),
            DATEADD(MONTH, c.parcelaDefault, c.dataConcessao)) AS dataRec,
    c.parcela * (1 - POWER(CAST(1 + c.taxa AS FLOAT), -(c.prazo - c.parcelaDefault + 1)))
              / c.taxa AS saldoDefault,
    CASE WHEN c.possuiGarantia = 1 THEN 0.45 + c.uRec2 * 0.35    
         ELSE 0.05 + c.uRec2 * 0.25 END AS taxaRec) r
WHERE c.parcelaDefault IS NOT NULL
  AND c.curado = 0
  AND r.dataRec <= @dataBase;

EXEC dbo.sp_AtualizarPosicaoMensal @dataBase = @dataBase;

SELECT 'Associados' AS tabela, COUNT(*) AS linhas FROM dbo.Associados
UNION ALL SELECT 'Contratos',     COUNT(*) FROM dbo.Contratos
UNION ALL SELECT 'Parcelas',      COUNT(*) FROM dbo.Parcelas
UNION ALL SELECT 'Recuperacoes',  COUNT(*) FROM dbo.Recuperacoes
UNION ALL SELECT 'PosicaoMensal', COUNT(*) FROM dbo.PosicaoMensal;
GO