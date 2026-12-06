# Clínica Médica — E4/E5

Banco de dados de uma clínica médica em PostgreSQL 15: esquema (E4), carga de
dados fictícios, testes das regras de negócio e a entrega da E5 (12 consultas e
2 visões).

## Estrutura

```text
.
├── compose.yml                 # PostgreSQL 15 em Docker
├── .env.example                # modelo de variáveis (copie para .env)
├── db/
│   ├── 01_esquema.sql          # DDL: tabelas, restrições e índices
│   ├── 02_carga.sql            # carga determinística (~270 mil consultas)
│   └── 03_verificacao.sql      # testes das regras de negócio (T01–T54)
├── entrega/
│   ├── sql/
│   │   ├── 04_consultas.sql    # 12 consultas da E5
│   │   └── 05_visoes.sql       # 2 visões da E5
│   └── grupo11_E5.zip          # pacote final (pasta sql/ dentro)
└── docs/
    ├── divisao/                # imagens da divisão do trabalho
    └── contribuicoes/          # versões por pessoa e consolidadas
        ├── pessoa2/
        ├── pessoa5/
        └── geral/
```

## Como rodar

Pré-requisitos: Docker e Docker Compose.

```bash
cp .env.example .env
docker compose up -d
```

Carregue o banco nesta ordem:

```bash
docker compose exec -T database-pg psql -U e4-ddl -d e4-ddl < db/01_esquema.sql
docker compose exec -T database-pg psql -U e4-ddl -d e4-ddl < db/02_carga.sql
docker compose exec -T database-pg psql -U e4-ddl -d e4-ddl < db/03_verificacao.sql
```

Para rodar a entrega:

```bash
docker compose exec -T database-pg psql -U e4-ddl -d e4-ddl -f - < entrega/sql/04_consultas.sql
docker compose exec -T database-pg psql -U e4-ddl -d e4-ddl -f - < entrega/sql/05_visoes.sql
```

O `03_verificacao.sql` termina com um resumo dos testes (OK/FALHOU). A carga é
determinística e usa 20/11/2026 como data de referência.

## Entrega E5

O pacote `entrega/grupo11_E5.zip` contém `sql/04_consultas.sql` e
`sql/05_visoes.sql`. As consultas cobrem as quatro formas de junção, junção
externa, diferença, divisão, `GROUP BY`/`HAVING` e subconsultas correlacionadas.
As duas visões trazem o ator, a justificativa e a análise de atualizabilidade.
