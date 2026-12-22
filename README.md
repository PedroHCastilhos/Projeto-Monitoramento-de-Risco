# Monitoramento de Risco de Crédito

Banco de dados em **SQL Server** e dashboard em **Power BI** para monitorar uma carteira de crédito simulada de uma cooperativa fictícia.

> Todos os dados são **100% fictícios**, gerados por script. Nenhum dado, tabela ou regra de instituição real foi utilizado.

## Perguntas que o projeto responde

- Onde a carteira está piorando: em quais produtos, segmentos, regiões e canais?
- As concessões recentes (safras) estão melhores ou piores que as anteriores?
- Quantos contratos migram para faixas de atraso maiores, e quantos se recuperam?
- Quanto a carteira pode perder? (perda esperada = EAD × PD × LGD)

## Modelo de dados

![Modelo de dados](docs/modelo-dados.png)

| Tabela | Conteúdo |
|---|---|
| `Associados` | Renda, data de nascimento, segmento, região e canal (Digital/Agência) |
| `Produtos` | Crédito pessoal, consignado, veículo, rural e imobiliário, com indicação de garantia |
| `Contratos` | Valor, prazo, taxa de juros mensal e data de concessão |
| `Parcelas` | Vencimento, valor, data e valor pago (em aberto quando a data de pagamento é nula) |
| `Recuperacoes` | Valores recuperados depois da inadimplência |
| `PosicaoMensal` | Saldo devedor e faixa de atraso de cada contrato em cada fim de mês |

`PosicaoMensal` é calculada a partir das parcelas pela procedure `sp_AtualizarPosicaoMensal`.

## Como executar

1. Instale o SQL Server (Developer ou Express) e o SSMS.
2. Execute os scripts da pasta `sql/` no SSMS, nesta ordem:
   - `01_criar_tabelas.sql`: cria o banco, as tabelas, os índices e a procedure
   - `02_inserir_dados.sql`: gera cerca de 5 mil associados e 8 mil contratos, com histórico de jan/2023 a nov/2026
   - `03_criar_views.sql`: cria as views usadas pelo Power BI
4. No Power BI, conecte em `localhost`, banco `MonitoramentoDeRisco`, e importe as views `vw_*`.

## Views para o BI

| View | Uso |
|---|---|
| `vw_PosicaoMensal` | Saldo, faixa de atraso, inadimplência 90+ e perda esperada por contrato e mês |
| `vw_Contratos` | Produto, garantia, taxa e safra |
| `vw_Associados` | Faixa de renda, faixa etária, segmento, região e canal |
| `vw_Safras` | Curva de inadimplência 90+ por safra e meses desde a concessão |
| `vw_MigracaoRisco` | Matriz de migração entre faixas de atraso de um mês para o outro |
| `vw_Recuperacoes` | Valores recuperados por contrato |

## Premissas da simulação

- A chance de inadimplência depende do produto, segmento, canal, idade e comprometimento de renda.
- A safra do 1º semestre de 2025 foi gerada com risco maior, para que a análise de safras tenha algo a detectar.
- Parte dos contratos inadimplentes se recupera; contratos com garantia recuperam mais.
- PD e LGD usados na perda esperada são **parâmetros ilustrativos**, sem relação com modelos reais.
- Contratos em default permanecem na carteira; a faixa "Acima de 360 dias" pode ser filtrada no BI para simular a baixa para prejuízo.

## Tecnologias

SQL Server 2025 · T-SQL (views, procedure, CTEs, window functions) · Power BI · Git/GitHub
