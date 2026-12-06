# Clínica Médica — E4/E5

Banco de dados de uma clínica médica em PostgreSQL 15: esquema (E4), carga de
dados fictícios, testes das regras de negócio e o SQL de trabalho para E5/E6 (12 consultas,
2 visões e o primeiro gatilho).

## Estrutura

```text
.
├── compose.yml                 # PostgreSQL 15 em Docker
├── .env.example                # modelo de variáveis (copie para .env)
├── db/
│   ├── 01_esquema.sql          # DDL: tabelas, restrições e índices
│   ├── 02_carga.sql            # carga determinística (~247 mil consultas)
│   └── 03_verificacao.sql      # testes das regras de negócio (T01–T54)
├── entrega/
│   ├── sql/
│   │   ├── 04_consultas.sql    # 12 consultas da E5
│   │   ├── 05_visoes.sql       # 2 visões da E5
│   │   ├── 06_triggers.sql     # gatilho RN05
│   │   └── 06_testes_triggers.sql # casos positivo e negativo da RN05
│   └── grupo11_E5.zip          # pacote original da E5 (histórico)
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

O esquema recria as tabelas. Use um banco local de teste, não uma base com dados
que precisem ser preservados.

Para instalar e verificar o primeiro gatilho da E6 depois da carga:

```bash
docker compose exec -T database-pg psql -v ON_ERROR_STOP=1 -U e4-ddl -d e4-ddl -f - < entrega/sql/06_triggers.sql
docker compose exec -T database-pg psql -v ON_ERROR_STOP=1 -U e4-ddl -d e4-ddl -f - < entrega/sql/06_testes_triggers.sql
```

O teste aceita 15 consultas ativas no dia, verifica que a 16ª é bloqueada pela
RN05 e desfaz as inserções de teste com `ROLLBACK`.

## Entrega E5

O pacote `entrega/grupo11_E5.zip` preserva o que foi empacotado na E5. Para a
versão revisada, use os arquivos soltos em `entrega/sql/`. A consulta 7 usa
divisão relacional para listar os médicos escalados em todos os dias de
funcionamento; a consulta 8 conta os médicos por especialidade com
`RIGHT OUTER JOIN`, sem excluir especialidades com zero vínculos.
As duas visões trazem o ator, a justificativa e a análise de atualizabilidade.

## Entrega E6

Veja o [checklist de finalização](docs/e6-checklist.md).
